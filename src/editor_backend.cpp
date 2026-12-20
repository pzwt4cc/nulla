#include "editor_backend.h"
#include "nulla_core.h"
#include "theme_palette.h"
#include "update_manager.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QEvent>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaProperty>
#include <QPointer>
#include <QQuickWindow>
#if defined(Q_OS_WIN)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <objbase.h>
#include <shobjidl.h>
#include <windows.h>
#include <string>
#include <utility>
#include <vector>
#else
#include <QFileDialog>
#include <QMessageBox>
#include <QPushButton>
#endif
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QStyleHints>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <utility>

namespace {

struct FileFormatEntry {
  const char *filter;
  const char *defaultExt;
  const char *langId;
};

constexpr FileFormatEntry kFileFormats[] = {
    {nullptr, "txt", "plain"},
    {"Markdown (*.md *.markdown)", "md", "markdown"},
    {"Python (*.py *.pyw)", "py", "python"},
    {"JavaScript / TypeScript (*.js *.mjs *.ts *.tsx *.jsx *.qml)", "js", "js"},
    {"C (*.c *.h)", "c", "c"},
    {"C++ (*.cpp *.cc *.cxx *.hpp)", "cpp", "c"},
    {"Rust (*.rs)", "rs", "rust"},
    {"Go (*.go)", "go", "go"},
    {"Shell Script (*.sh *.bash *.zsh)", "sh", "bash"},
    {"JSON (*.json *.jsonc)", "json", "json"},
    {"YAML (*.yml *.yaml)", "yaml", "yaml"},
    {"TOML (*.toml)", "toml", "toml"},
    {"INI / Config (*.ini *.conf *.cfg *.desktop *.service *.env)", "ini",
     "ini"},
    {"HTML / XML (*.html *.htm *.xml *.svg *.qrc)", "html", "html"},
    {"CSS (*.css *.scss)", "css", "css"},
    {"SQL (*.sql *.ddl *.dml)", "sql", "sql"},
    {"Makefile (*.mk)", "mk", "make"},
};

QString uiStr(const QVariantMap &ui, const QString &key,
              const QString &fallback) {
  const QString val = ui.value(key).toString();
  return val.isEmpty() ? fallback : val;
}

QString filterStringForEntry(const FileFormatEntry &entry,
                             const QString &txtFilterLabel) {
  if (!entry.filter) {
    return txtFilterLabel + QStringLiteral(" (*.txt)");
  }
  return QLatin1String(entry.filter);
}

#if !defined(Q_OS_WIN)
QString buildDialogFilters(bool allFilesFirst, const QString &txtFilterLabel,
                           const QString &allFilterLabel) {
  QStringList list;
  const QString allFilter = allFilterLabel + QStringLiteral(" (*)");
  if (allFilesFirst) {
    list.append(allFilter);
  }
  for (const auto &entry : kFileFormats) {
    list.append(filterStringForEntry(entry, txtFilterLabel));
  }
  if (!allFilesFirst) {
    list.append(allFilter);
  }
  return list.join(QStringLiteral(";;"));
}
#endif

bool filterMatchesSuffix(const QString &filterStr, const QString &suffix) {
  if (suffix.isEmpty()) {
    return false;
  }
  const int open = filterStr.lastIndexOf(QLatin1Char('('));
  const int close = filterStr.lastIndexOf(QLatin1Char(')'));
  if (open < 0 || close <= open) {
    return false;
  }
  const QStringList patterns = filterStr.mid(open + 1, close - open - 1)
                                   .split(QLatin1Char(' '), Qt::SkipEmptyParts);
  const QString target = QStringLiteral("*.") + suffix.toLower();
  for (const QString &pat : patterns) {
    if (pat.compare(target, Qt::CaseInsensitive) == 0) {
      return true;
    }
  }
  return false;
}

QString defaultExtForFilter(const QString &selectedFilter,
                            const QString &txtFilterLabel) {
  for (const auto &entry : kFileFormats) {
    if (selectedFilter == filterStringForEntry(entry, txtFilterLabel)) {
      return QLatin1String(entry.defaultExt);
    }
  }
  return QString();
}

const FileFormatEntry *entryForLanguageId(const QString &langId) {
  if (langId.isEmpty() || langId == QStringLiteral("auto") ||
      langId == QStringLiteral("plain")) {
    return &kFileFormats[0];
  }
  for (const auto &entry : kFileFormats) {
    if (langId == QLatin1String(entry.langId)) {
      return &entry;
    }
  }
  return &kFileFormats[0];
}

bool ensureBundledFontsLoaded() {
  static bool loaded = false;
  static bool hasJetBrains = false;
  if (loaded) {
    return hasJetBrains;
  }
  loaded = true;
  const char *const paths[] = {
      ":/assets/fonts/JetBrainsMono-Regular.ttf",
      ":/assets/fonts/JetBrainsMono-Medium.ttf",
      ":/assets/fonts/JetBrainsMono-Bold.ttf",
      ":/assets/fonts/JetBrainsMono-Italic.ttf",
  };
  for (const char *path : paths) {
    const int id = QFontDatabase::addApplicationFont(QLatin1String(path));
    if (id >= 0 && QFontDatabase::applicationFontFamilies(id).contains(
                       QStringLiteral("JetBrains Mono"), Qt::CaseInsensitive)) {
      hasJetBrains = true;
    }
  }
  return hasJetBrains;
}

QString pickMonoFontFamily() {
  if (ensureBundledFontsLoaded()) {
    return QStringLiteral("JetBrains Mono");
  }
  const QStringList available = QFontDatabase::families();
  const char *const preferred[] = {"JetBrains Mono",
                                   "IBM Plex Mono",
                                   "Cascadia Mono",
                                   "Cascadia Code",
                                   "CaskaydiaCove Nerd Font Mono",
                                   "Fira Code",
                                   "FiraCode Nerd Font Mono",
                                   "Consolas",
                                   "Hack",
                                   "Adwaita Mono",
                                   "Ubuntu Mono",
                                   "Liberation Mono"};
  for (const char *name : preferred) {
    const QString qname = QLatin1String(name);
    if (available.contains(qname, Qt::CaseInsensitive)) {
      return qname;
    }
  }
  return QFontDatabase::systemFont(QFontDatabase::FixedFont).family();
}

QStringList collectMonoFontFamilies(const QString &activeFallback) {
  QStringList result;
  const QStringList latin = QFontDatabase::families(QFontDatabase::Latin);
  for (const QString &fam : latin) {
    if (QFontDatabase::isFixedPitch(fam) &&
        !QFontDatabase::isPrivateFamily(fam)) {
      result.append(fam);
    }
  }
  if (result.isEmpty()) {
    const QStringList all = QFontDatabase::families();
    for (const QString &fam : all) {
      if (QFontDatabase::isFixedPitch(fam) &&
          !QFontDatabase::isPrivateFamily(fam)) {
        result.append(fam);
      }
    }
  }
  if (!activeFallback.isEmpty() &&
      !result.contains(activeFallback, Qt::CaseInsensitive)) {
    result.append(activeFallback);
  }
  std::sort(result.begin(), result.end(),
            [](const QString &a, const QString &b) {
              return a.compare(b, Qt::CaseInsensitive) < 0;
            });
  return result;
}

QStringList collectUiFontFamilies(const QString &activeFallback) {
  QStringList result;
  const QStringList latin = QFontDatabase::families(QFontDatabase::Latin);
  for (const QString &fam : latin) {
    if (!QFontDatabase::isPrivateFamily(fam)) {
      result.append(fam);
    }
  }
  if (result.isEmpty()) {
    const QStringList all = QFontDatabase::families();
    for (const QString &fam : all) {
      if (!QFontDatabase::isPrivateFamily(fam)) {
        result.append(fam);
      }
    }
  }
  if (!activeFallback.isEmpty() &&
      !result.contains(activeFallback, Qt::CaseInsensitive)) {
    result.append(activeFallback);
  }
  std::sort(result.begin(), result.end(),
            [](const QString &a, const QString &b) {
              return a.compare(b, Qt::CaseInsensitive) < 0;
            });
  return result;
}

bool isValidEntryName(const QString &name) {
  if (name.isEmpty() || name == QStringLiteral(".") ||
      name == QStringLiteral("..")) {
    return false;
  }
  return !name.contains(QLatin1Char('/')) && !name.contains(QLatin1Char('\\'));
}

constexpr Qt::CaseSensitivity kPathCase =
#if defined(Q_OS_WIN)
    Qt::CaseInsensitive;
#else
    Qt::CaseSensitive;
#endif

bool samePath(const QString &a, const QString &b) {
  return !a.isEmpty() && a.compare(b, kPathCase) == 0;
}

bool existsOrSymlink(const QString &path) {
  const QFileInfo fi(path);
  return fi.exists() || fi.isSymLink();
}

bool isSameOrChildPath(const QString &path, const QString &base) {
  if (samePath(path, base)) {
    return true;
  }
  if (path.isEmpty() || base.isEmpty()) {
    return false;
  }
  const QString prefix =
      base.endsWith(QLatin1Char('/')) ? base : base + QLatin1Char('/');
  return path.startsWith(prefix, kPathCase);
}

QString normalizeFilePath(const QString &rawPath) {
  QString path = rawPath;
  const QUrl url(rawPath);
  if (url.isValid() && url.isLocalFile()) {
    path = url.toLocalFile();
  }
  return QFileInfo(path).absoluteFilePath();
}

QString applySaveFilterSuffix(const QString &path,
                              const QString &selectedFilter,
                              const QString &txtFilterLabel) {
  if (path.isEmpty() || existsOrSymlink(path)) {
    return path;
  }
  const QString ext = defaultExtForFilter(selectedFilter, txtFilterLabel);
  if (ext.isEmpty()) {
    return path;
  }
  const QFileInfo fi(path);
  const QString name = fi.fileName();
  if (name.isEmpty() || name.contains(QLatin1Char('.'))) {
    return path;
  }
  return path + QLatin1Char('.') + ext;
}

#if defined(Q_OS_WIN)
struct WinComGuard {
  bool shouldUninit = false;
  WinComGuard() {
    const HRESULT hr =
        CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    shouldUninit = (hr == S_OK || hr == S_FALSE);
  }
  ~WinComGuard() {
    if (shouldUninit) {
      CoUninitialize();
    }
  }
};

QString winShellItemPath(IShellItem *item) {
  if (!item) {
    return QString();
  }
  PWSTR raw = nullptr;
  QString out;
  if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &raw)) && raw) {
    out = QString::fromWCharArray(raw);
    CoTaskMemFree(raw);
  }
  return out;
}

void winSetInitialFolder(IFileDialog *dlg, const QString &dirPath) {
  if (!dlg || dirPath.isEmpty()) {
    return;
  }
  const QString native = QDir::toNativeSeparators(dirPath);
  IShellItem *folder = nullptr;
  if (SUCCEEDED(SHCreateItemFromParsingName(
          reinterpret_cast<LPCWSTR>(native.utf16()), nullptr,
          IID_PPV_ARGS(&folder))) &&
      folder) {
    dlg->SetFolder(folder);
    folder->Release();
  }
}

void winApplyFilters(IFileDialog *dlg, bool allFilesFirst,
                     const QString &txtLabel, const QString &allLabel,
                     UINT defaultFilter1Based, QStringList &outFilterStrings) {
  outFilterStrings.clear();
  std::vector<std::pair<std::wstring, std::wstring>> specs;
  auto pushAll = [&]() {
    const QString label = allLabel + QStringLiteral(" (*)");
    outFilterStrings.append(label);
    specs.emplace_back((allLabel + QStringLiteral(" (*.*)")).toStdWString(),
                       L"*.*");
  };
  if (allFilesFirst) {
    pushAll();
  }
  for (const auto &entry : kFileFormats) {
    const QString full = filterStringForEntry(entry, txtLabel);
    outFilterStrings.append(full);
    const int open = full.lastIndexOf(QLatin1Char('('));
    const int close = full.lastIndexOf(QLatin1Char(')'));
    QString spec = (open >= 0 && close > open)
                       ? full.mid(open + 1, close - open - 1)
                       : QStringLiteral("*.*");
    spec.replace(QLatin1Char(' '), QLatin1Char(';'));
    specs.emplace_back(full.toStdWString(), spec.toStdWString());
  }
  if (!allFilesFirst) {
    pushAll();
  }
  std::vector<COMDLG_FILTERSPEC> rawSpecs(specs.size());
  for (size_t i = 0; i < specs.size(); ++i) {
    rawSpecs[i].pszName = specs[i].first.c_str();
    rawSpecs[i].pszSpec = specs[i].second.c_str();
  }
  dlg->SetFileTypes(static_cast<UINT>(rawSpecs.size()), rawSpecs.data());
  if (defaultFilter1Based >= 1 &&
      defaultFilter1Based <= static_cast<UINT>(rawSpecs.size())) {
    dlg->SetFileTypeIndex(defaultFilter1Based);
  }
}

void winUpdateDefaultExtForFilter(IFileDialog *dlg, UINT idx1Based,
                                  bool allFilesFirst) {
  if (!dlg || allFilesFirst) {
    return;
  }
  const size_t count = sizeof(kFileFormats) / sizeof(kFileFormats[0]);
  if (idx1Based >= 1 && idx1Based <= count) {
    const QString ext = QLatin1String(kFileFormats[idx1Based - 1].defaultExt);
    dlg->SetDefaultExtension(reinterpret_cast<LPCWSTR>(ext.utf16()));
  } else {
    dlg->SetDefaultExtension(L"");
  }
}

class WinSaveDialogEvents final : public IFileDialogEvents {
public:
  IFACEMETHODIMP QueryInterface(REFIID riid, void **ppv) override {
    if (!ppv) {
      return E_POINTER;
    }
    if (riid == IID_IUnknown || riid == IID_IFileDialogEvents) {
      *ppv = static_cast<IFileDialogEvents *>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }
  IFACEMETHODIMP_(ULONG) AddRef() override {
    return static_cast<ULONG>(InterlockedIncrement(&m_ref));
  }
  IFACEMETHODIMP_(ULONG) Release() override {
    const ULONG c = static_cast<ULONG>(InterlockedDecrement(&m_ref));
    if (c == 0) {
      delete this;
    }
    return c;
  }
  IFACEMETHODIMP OnFileOk(IFileDialog *) override { return E_NOTIMPL; }
  IFACEMETHODIMP OnFolderChanging(IFileDialog *, IShellItem *) override {
    return E_NOTIMPL;
  }
  IFACEMETHODIMP OnFolderChange(IFileDialog *) override { return E_NOTIMPL; }
  IFACEMETHODIMP OnSelectionChange(IFileDialog *) override { return E_NOTIMPL; }
  IFACEMETHODIMP OnShareViolation(IFileDialog *, IShellItem *,
                                  FDE_SHAREVIOLATION_RESPONSE *) override {
    return E_NOTIMPL;
  }
  IFACEMETHODIMP OnTypeChange(IFileDialog *dlg) override {
    UINT idx = 0;
    if (dlg && SUCCEEDED(dlg->GetFileTypeIndex(&idx))) {
      winUpdateDefaultExtForFilter(dlg, idx, false);
    }
    return S_OK;
  }
  IFACEMETHODIMP OnOverwrite(IFileDialog *, IShellItem *,
                             FDE_OVERWRITE_RESPONSE *) override {
    return E_NOTIMPL;
  }

private:
  ~WinSaveDialogEvents() = default;
  LONG m_ref = 1;
};

QString winPickFileDialog(bool saveMode, const QString &title,
                          const QString &initialPath, bool allFilesFirst,
                          const QString &txtLabel, const QString &allLabel,
                          UINT defaultFilter1Based, QString *outSelectedFilter) {
  WinComGuard com;
  IFileDialog *dlg = nullptr;
  const CLSID clsid = saveMode ? CLSID_FileSaveDialog : CLSID_FileOpenDialog;
  if (FAILED(CoCreateInstance(clsid, nullptr, CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&dlg))) ||
      !dlg) {
    return QString();
  }

  DWORD opts = 0;
  dlg->GetOptions(&opts);
  opts |= FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST;
  opts |= saveMode ? FOS_OVERWRITEPROMPT : FOS_FILEMUSTEXIST;
  dlg->SetOptions(opts);
  dlg->SetTitle(reinterpret_cast<LPCWSTR>(title.utf16()));

  QStringList filterStrings;
  winApplyFilters(dlg, allFilesFirst, txtLabel, allLabel, defaultFilter1Based,
                  filterStrings);

  WinSaveDialogEvents *events = nullptr;
  DWORD cookie = 0;
  bool advised = false;
  if (saveMode) {
    winUpdateDefaultExtForFilter(dlg, defaultFilter1Based, allFilesFirst);
    events = new WinSaveDialogEvents();
    advised = SUCCEEDED(dlg->Advise(events, &cookie));
    const QFileInfo fi(initialPath);
    winSetInitialFolder(dlg, fi.absolutePath());
    const QString fname = fi.fileName();
    if (!fname.isEmpty()) {
      dlg->SetFileName(reinterpret_cast<LPCWSTR>(fname.utf16()));
    }
  } else {
    winSetInitialFolder(dlg, initialPath);
  }

  QString chosen;
  if (SUCCEEDED(dlg->Show(GetActiveWindow()))) {
    IShellItem *item = nullptr;
    if (SUCCEEDED(dlg->GetResult(&item)) && item) {
      chosen = winShellItemPath(item);
      item->Release();
    }
    if (outSelectedFilter) {
      UINT idx = 0;
      if (SUCCEEDED(dlg->GetFileTypeIndex(&idx)) && idx >= 1 &&
          static_cast<qsizetype>(idx - 1) < filterStrings.size()) {
        *outSelectedFilter = filterStrings.at(static_cast<qsizetype>(idx - 1));
      }
    }
  }
  if (advised) {
    dlg->Unadvise(cookie);
  }
  if (events) {
    events->Release();
  }
  dlg->Release();
  return chosen;
}

QString winPickFolderDialog(const QString &title, const QString &initialDir) {
  WinComGuard com;
  IFileDialog *dlg = nullptr;
  if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dlg))) ||
      !dlg) {
    return QString();
  }
  DWORD opts = 0;
  dlg->GetOptions(&opts);
  dlg->SetOptions(opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM |
                  FOS_PATHMUSTEXIST);
  dlg->SetTitle(reinterpret_cast<LPCWSTR>(title.utf16()));
  winSetInitialFolder(dlg, initialDir);
  QString chosen;
  if (SUCCEEDED(dlg->Show(GetActiveWindow()))) {
    IShellItem *item = nullptr;
    if (SUCCEEDED(dlg->GetResult(&item)) && item) {
      chosen = winShellItemPath(item);
      item->Release();
    }
  }
  dlg->Release();
  return chosen;
}
#endif

}

TabModel::TabModel(QObject *parent) : QAbstractListModel(parent) {}

int TabModel::rowCount(const QModelIndex &parent) const {
  if (parent.isValid()) {
    return 0;
  }
  return m_tabs.size();
}

QVariant TabModel::data(const QModelIndex &index, int role) const {
  if (!index.isValid() || index.row() < 0 || index.row() >= m_tabs.size()) {
    return QVariant();
  }
  if (role == SessionRole) {
    return QVariant::fromValue<QObject *>(m_tabs.at(index.row()));
  }
  return QVariant();
}

QHash<int, QByteArray> TabModel::roleNames() const {
  return {{SessionRole, QByteArrayLiteral("session")}};
}

TabSession *TabModel::at(int index) const {
  if (index < 0 || index >= m_tabs.size()) {
    return nullptr;
  }
  return m_tabs.at(index);
}

int TabModel::indexOf(TabSession *tab) const { return m_tabs.indexOf(tab); }

void TabModel::append(TabSession *tab) {
  const int row = m_tabs.size();
  beginInsertRows(QModelIndex(), row, row);
  m_tabs.append(tab);
  endInsertRows();
}

TabSession *TabModel::takeAt(int index) {
  if (index < 0 || index >= m_tabs.size()) {
    return nullptr;
  }
  beginRemoveRows(QModelIndex(), index, index);
  TabSession *removed = m_tabs.takeAt(index);
  endRemoveRows();
  return removed;
}

void TabModel::move(int from, int to) {
  if (from < 0 || from >= m_tabs.size() || to < 0 || to >= m_tabs.size() ||
      from == to) {
    return;
  }
  beginMoveRows(QModelIndex(), from, from, QModelIndex(),
                to > from ? to + 1 : to);
  m_tabs.move(from, to);
  endMoveRows();
}

EditorBackend::EditorBackend(QObject *parent)
    : QObject(parent), m_tabModel(this),
      m_showWindowControls(nulla::theme::detectWindowControls()),
      m_monoFontFamily(pickMonoFontFamily()),
      m_defaultUiFontFamily(QGuiApplication::font().family()),
      m_uiFontFamily(m_defaultUiFontFamily),
      m_themeWatcher(new QFileSystemWatcher(this)),
      m_themeReloadTimer(new QTimer(this)),
      m_saveSettingsTimer(new QTimer(this)), m_updater(new UpdateManager(this)) {
  m_saveSettingsTimer->setSingleShot(true);
  m_saveSettingsTimer->setInterval(250);
  connect(m_saveSettingsTimer, &QTimer::timeout, this,
          &EditorBackend::saveSettings);
  m_themeReloadTimer->setSingleShot(true);
  m_themeReloadTimer->setInterval(80);
  connect(m_themeReloadTimer, &QTimer::timeout, this,
          &EditorBackend::onThemeFilesChanged);
  connect(m_themeWatcher, &QFileSystemWatcher::fileChanged, m_themeReloadTimer,
          QOverload<>::of(&QTimer::start));
  connect(m_themeWatcher, &QFileSystemWatcher::directoryChanged,
          m_themeReloadTimer, QOverload<>::of(&QTimer::start));

  initTranslations();
  loadSettings();
  const QString effectiveUiFont =
      m_singleFont ? m_monoFontFamily : m_uiFontFamily;
  if (!effectiveUiFont.isEmpty() && effectiveUiFont != m_defaultUiFontFamily) {
    QFont appFont = QGuiApplication::font();
    appFont.setFamily(effectiveUiFont);
    QGuiApplication::setFont(appFont);
    QTimer::singleShot(0, this, &EditorBackend::applyUiFont);
  }
  applyUiLanguageStrings();
  rebuildThemePalette();
  updateThemeWatches();
  m_tabModel.append(createSession());
  m_activeTabIndex = 0;

  if (QGuiApplication::styleHints()) {
    connect(QGuiApplication::styleHints(), &QStyleHints::colorSchemeChanged,
            this, &EditorBackend::onSystemColorSchemeChanged);
  }
  if (QCoreApplication::instance()) {
    QCoreApplication::instance()->installEventFilter(this);
  }
}

EditorBackend::~EditorBackend() {
  if (m_saveSettingsTimer && m_saveSettingsTimer->isActive()) {
    m_saveSettingsTimer->stop();
    saveSettings();
  }
}

void EditorBackend::initTranslations() {
  m_translations.clear();
  m_uiLanguagesModel.clear();

  QDir dir(QStringLiteral(":/i18n"));
  const QStringList files =
      dir.entryList({QStringLiteral("*.json")}, QDir::Files, QDir::Name);
  QVector<QPair<QString, QString>> metaList;

  for (const QString &fileName : files) {
    QFile f(dir.filePath(fileName));
    if (!f.open(QIODevice::ReadOnly)) {
      continue;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) {
      continue;
    }
    const QJsonObject root = doc.object();
    const QJsonObject meta = root.value(QStringLiteral("_meta")).toObject();
    const QString baseId = QFileInfo(fileName).completeBaseName();
    const QString id = meta.value(QStringLiteral("id")).toString(baseId);
    const QString name = meta.value(QStringLiteral("name")).toString(id);

    QVariantMap map;
    for (auto it = root.constBegin(); it != root.constEnd(); ++it) {
      if (it.key() != QStringLiteral("_meta") && it.value().isString()) {
        map.insert(it.key(), it.value().toString());
      }
    }
    m_translations.insert(id, map);
    metaList.append({id, name});
  }

  std::sort(metaList.begin(), metaList.end(), [](const auto &a, const auto &b) {
    if (a.first == QStringLiteral("en"))
      return true;
    if (b.first == QStringLiteral("en"))
      return false;
    return a.first < b.first;
  });

  for (const auto &entry : metaList) {
    QVariantMap item;
    item.insert(QStringLiteral("id"), entry.first);
    item.insert(QStringLiteral("name"), entry.second);
    m_uiLanguagesModel.append(item);
  }
}

void EditorBackend::applyUiLanguageStrings() {
  QVariantMap merged = m_translations.value(QStringLiteral("en"));
  const QVariantMap active = m_translations.value(m_uiLanguage);
  for (auto it = active.constBegin(); it != active.constEnd(); ++it) {
    merged.insert(it.key(), it.value());
  }
  m_uiStrings = merged;
}

void EditorBackend::rebuildThemePalette() {
  m_theme = nulla::theme::buildThemePalette(m_themeMode, m_effectiveDark,
                                            &m_watchedThemeFiles);
}

void EditorBackend::updateThemeWatches() {
  nulla::theme::syncThemeWatcher(m_themeWatcher, m_themeMode,
                                 m_watchedThemeFiles);
}

TabSession *EditorBackend::createSession() {
  auto *tab = new TabSession(this);
  tab->setSyntaxEnabled(m_syntaxEnabled);
  tab->setSqlAutoUppercase(m_sqlAutoUppercase);
  connect(tab, &TabSession::errorOccurred, this, &EditorBackend::errorOccurred);
  connect(tab, &TabSession::languageChanged, this,
          &EditorBackend::languageChanged);
  return tab;
}

TabSession *EditorBackend::activeTab() const {
  return m_tabModel.at(m_activeTabIndex);
}

TabSession *EditorBackend::tabAtOrActive(int index) const {
  return (index >= 0 && index < m_tabModel.count()) ? m_tabModel.at(index)
                                                    : activeTab();
}

QString EditorBackend::workspaceName() const {
  if (m_workspaceRoot.isEmpty()) {
    return QString();
  }
  const QString name = QFileInfo(m_workspaceRoot).fileName();
  return name.isEmpty() ? m_workspaceRoot : name;
}

QString EditorBackend::languageId() const {
  TabSession *tab = activeTab();
  return tab ? tab->languageId() : QStringLiteral("auto");
}

QVariantList EditorBackend::languagesModel() const {
  QVariantList list;
  QVariantMap autoItem;
  autoItem.insert(QStringLiteral("id"), QStringLiteral("auto"));
  autoItem.insert(QStringLiteral("name"), QStringLiteral("Auto"));
  list.append(autoItem);

  const size_t count = nulla_supported_languages_count();
  for (size_t i = 0; i < count; ++i) {
    const uint8_t *idPtr = nullptr;
    size_t idLen = 0;
    const uint8_t *namePtr = nullptr;
    size_t nameLen = 0;
    if (nulla_supported_language_at(i, &idPtr, &idLen, &namePtr, &nameLen)) {
      QVariantMap item;
      item.insert(QStringLiteral("id"),
                  QString::fromUtf8(reinterpret_cast<const char *>(idPtr),
                                    static_cast<qsizetype>(idLen)));
      item.insert(QStringLiteral("name"),
                  QString::fromUtf8(reinterpret_cast<const char *>(namePtr),
                                    static_cast<qsizetype>(nameLen)));
      list.append(item);
    }
  }
  return list;
}

void EditorBackend::setActiveTabIndex(int index) {
  if (m_tabModel.count() == 0) {
    return;
  }
  const int clamped = qBound(0, index, m_tabModel.count() - 1);
  if (m_activeTabIndex == clamped) {
    return;
  }
  m_activeTabIndex = clamped;
  emit activeTabChanged();
  emit languageChanged();
}

void EditorBackend::setShowLineNumbers(bool show) {
  if (m_showLineNumbers == show) {
    return;
  }
  m_showLineNumbers = show;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setShowIndentGuides(bool show) {
  if (m_showIndentGuides == show) {
    return;
  }
  m_showIndentGuides = show;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setWordWrap(bool wrap) {
  if (m_wordWrap == wrap) {
    return;
  }
  m_wordWrap = wrap;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setSqlFormatOnSave(bool enabled) {
  if (m_sqlFormatOnSave == enabled) {
    return;
  }
  m_sqlFormatOnSave = enabled;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setSqlAutoUppercase(bool enabled) {
  if (m_sqlAutoUppercase == enabled) {
    return;
  }
  m_sqlAutoUppercase = enabled;
  propagateThemeAndSyntax();
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setCornerRadiusMode(int mode) {
  if (mode < RadiusOriginal || mode > RadiusSharp ||
      m_cornerRadiusMode == mode) {
    return;
  }
  m_cornerRadiusMode = mode;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setThemeMode(int mode) {
  if (mode < ThemeSystem || mode > ThemeCarbonNo8 || m_themeMode == mode) {
    return;
  }
  m_themeMode = mode;
  saveSettings();
  rebuildThemePalette();
  updateThemeWatches();
  propagateThemeAndSyntax();
  emit themeChanged();
  emit settingsChanged();
}

void EditorBackend::setLayoutMode(int mode) {
  if (mode < LayoutMinimal || mode > LayoutExpanded || m_layoutMode == mode) {
    return;
  }
  m_layoutMode = mode;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setMinimalCompact(bool compact) {
  if (m_minimalCompact == compact) {
    return;
  }
  m_minimalCompact = compact;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setSidebarOpen(bool open) {
  if (m_sidebarOpen == open) {
    return;
  }
  m_sidebarOpen = open;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setSidebarWidth(int width) {
  const int clamped = qBound(140, width, 480);
  if (m_sidebarWidth == clamped) {
    return;
  }
  m_sidebarWidth = clamped;
  scheduleSaveSettings();
  emit settingsChanged();
}

void EditorBackend::setSidebarScalePercent(int percent) {
  const int clamped = qBound(80, percent, 150);
  if (m_sidebarScalePercent == clamped) {
    return;
  }
  m_sidebarScalePercent = clamped;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setExpandedIconSize(int size) {
  const int clamped = qBound(14, size, 28);
  if (m_expandedIconSize == clamped) {
    return;
  }
  m_expandedIconSize = clamped;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setDeleteMode(int mode) {
  const int clamped = (mode == DeletePermanent) ? DeletePermanent : DeleteTrash;
  if (m_deleteMode == clamped) {
    return;
  }
  m_deleteMode = clamped;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setConfirmDelete(bool confirm) {
  if (m_confirmDelete == confirm) {
    return;
  }
  m_confirmDelete = confirm;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setOpenFileMode(int mode) {
  const int clamped =
      (mode == OpenInNewWindow) ? OpenInNewWindow : OpenInNewTab;
  if (m_openFileMode == clamped) {
    return;
  }
  m_openFileMode = clamped;
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setSyntaxEnabled(bool enabled) {
  if (m_syntaxEnabled == enabled) {
    return;
  }
  m_syntaxEnabled = enabled;
  saveSettings();
  propagateThemeAndSyntax();
  emit settingsChanged();
}

void EditorBackend::setLanguageId(const QString &id) {
  if (TabSession *tab = activeTab()) {
    tab->setLanguageId(id);
  }
}

void EditorBackend::setZoomPercent(int percent) {
  const int clamped = qBound(50, percent, 300);
  if (m_zoomPercent == clamped) {
    return;
  }
  m_zoomPercent = clamped;
  scheduleSaveSettings();
  emit settingsChanged();
}

void EditorBackend::setUiLanguage(const QString &lang) {
  const QString target =
      m_translations.contains(lang) ? lang : QStringLiteral("en");
  if (m_uiLanguage == target) {
    return;
  }
  m_uiLanguage = target;
  applyUiLanguageStrings();
  saveSettings();
  emit uiLanguageChanged();
}

QStringList EditorBackend::monoFontsModel() const {
  ensureMonoFontsLoaded();
  return m_monoFontsModel;
}

QStringList EditorBackend::uiFontsModel() const {
  ensureUiFontsLoaded();
  return m_uiFontsModel;
}

void EditorBackend::ensureMonoFontsLoaded() const {
  if (m_monoFontsLoaded) {
    return;
  }
  m_monoFontsModel = collectMonoFontFamilies(m_monoFontFamily);
  m_monoFontsLoaded = true;
}

void EditorBackend::ensureUiFontsLoaded() const {
  if (m_uiFontsLoaded) {
    return;
  }
  m_uiFontsModel = collectUiFontFamilies(m_uiFontFamily);
  m_uiFontsLoaded = true;
}

void EditorBackend::setMonoFontFamily(const QString &family) {
  QString target;
  const QString trimmed = family.trimmed();
  if (trimmed.isEmpty()) {
    target = pickMonoFontFamily();
  } else {
    ensureMonoFontsLoaded();
    for (const QString &candidate : std::as_const(m_monoFontsModel)) {
      if (candidate.compare(trimmed, Qt::CaseInsensitive) == 0) {
        target = candidate;
        break;
      }
    }
  }
  if (target.isEmpty() || m_monoFontFamily == target) {
    return;
  }
  m_monoFontFamily = target;
  if (m_singleFont) {
    applyUiFont();
  }
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setUiFontFamily(const QString &family) {
  QString target;
  const QString trimmed = family.trimmed();
  if (trimmed.isEmpty()) {
    target = m_defaultUiFontFamily;
  } else {
    ensureUiFontsLoaded();
    for (const QString &candidate : std::as_const(m_uiFontsModel)) {
      if (candidate.compare(trimmed, Qt::CaseInsensitive) == 0) {
        target = candidate;
        break;
      }
    }
  }
  if (target.isEmpty() || m_uiFontFamily == target) {
    return;
  }
  m_uiFontFamily = target;
  if (!m_singleFont) {
    applyUiFont();
  }
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::setSingleFont(bool single) {
  if (m_singleFont == single) {
    return;
  }
  m_singleFont = single;
  applyUiFont();
  saveSettings();
  emit settingsChanged();
}

void EditorBackend::zoomIn() { setZoomPercent(m_zoomPercent + 10); }

void EditorBackend::zoomOut() { setZoomPercent(m_zoomPercent - 10); }

void EditorBackend::zoomReset() { setZoomPercent(100); }

void EditorBackend::sidebarScaleIn() {
  setSidebarScalePercent(m_sidebarScalePercent + 10);
}

void EditorBackend::sidebarScaleOut() {
  setSidebarScalePercent(m_sidebarScalePercent - 10);
}

void EditorBackend::sidebarScaleReset() { setSidebarScalePercent(100); }

int EditorBackend::newTab(const QString &initialFilePath) {
  TabSession *tab = createSession();
  if (!initialFilePath.isEmpty() && !tab->loadFile(initialFilePath, true)) {
    tab->deleteLater();
    return -1;
  }
  m_tabModel.append(tab);
  const int newIdx = m_tabModel.count() - 1;
  m_activeTabIndex = newIdx;
  emit tabCountChanged();
  emit activeTabChanged();
  emit languageChanged();
  return newIdx;
}

void EditorBackend::activateTab(int index) { setActiveTabIndex(index); }

void EditorBackend::nextTab() {
  if (m_tabModel.count() <= 1) {
    return;
  }
  setActiveTabIndex((m_activeTabIndex + 1) % m_tabModel.count());
}

void EditorBackend::prevTab() {
  if (m_tabModel.count() <= 1) {
    return;
  }
  setActiveTabIndex((m_activeTabIndex - 1 + m_tabModel.count()) %
                    m_tabModel.count());
}

void EditorBackend::moveTab(int from, int to) {
  const int count = m_tabModel.count();
  if (from < 0 || from >= count || to < 0 || to >= count || from == to) {
    return;
  }
  m_tabModel.move(from, to);
  const int prevActive = m_activeTabIndex;
  if (m_activeTabIndex == from) {
    m_activeTabIndex = to;
  } else if (from < m_activeTabIndex && m_activeTabIndex <= to) {
    m_activeTabIndex--;
  } else if (to <= m_activeTabIndex && m_activeTabIndex < from) {
    m_activeTabIndex++;
  }
  if (m_activeTabIndex != prevActive) {
    emit activeTabChanged();
  }
}

int EditorBackend::indexOfTab(QObject *session) const {
  return m_tabModel.indexOf(qobject_cast<TabSession *>(session));
}

void EditorBackend::closeTabImmediate(int index) {
  if (index < 0 || index >= m_tabModel.count()) {
    return;
  }
  if (m_tabModel.count() == 1) {
    m_tabModel.at(0)->resetEmpty();
    return;
  }
  TabSession *removed = m_tabModel.takeAt(index);
  if (removed) {
    removed->deleteLater();
  }
  if (m_activeTabIndex >= m_tabModel.count()) {
    m_activeTabIndex = m_tabModel.count() - 1;
  } else if (index < m_activeTabIndex) {
    m_activeTabIndex--;
  }
  emit tabCountChanged();
  emit activeTabChanged();
  emit languageChanged();
}

bool EditorBackend::isTabModified(int index) const {
  TabSession *tab = m_tabModel.at(index);
  return tab ? tab->modified() : false;
}

bool EditorBackend::isActivePristineUntitled() const {
  TabSession *tab = activeTab();
  return tab ? tab->isPristineUntitled() : false;
}

QString EditorBackend::tabFileName(int index) const {
  TabSession *tab = m_tabModel.at(index);
  return tab ? tab->fileName() : QStringLiteral("Untitled");
}

int EditorBackend::firstModifiedTabIndex() const {
  const auto &tabs = m_tabModel.tabs();
  for (int i = 0; i < tabs.size(); ++i) {
    if (tabs.at(i)->modified()) {
      return i;
    }
  }
  return -1;
}

int EditorBackend::findOpenTabByPath(const QString &absPath) const {
  const auto &tabs = m_tabModel.tabs();
  for (int i = 0; i < tabs.size(); ++i) {
    if (samePath(tabs.at(i)->filePath(), absPath)) {
      return i;
    }
  }
  return -1;
}

bool EditorBackend::loadFile(const QString &path, bool allowMissing) {
  const QString absPath = normalizeFilePath(path);
  if (QFileInfo(absPath).isDir()) {
    return openFolder(absPath);
  }
  const int existing = findOpenTabByPath(absPath);
  if (existing >= 0) {
    setActiveTabIndex(existing);
    return true;
  }
  TabSession *cur = activeTab();
  if (cur && cur->isPristineUntitled()) {
    return cur->loadFile(absPath, allowMissing);
  }
  const int idx = newTab();
  TabSession *created = m_tabModel.at(idx);
  if (!created || !created->loadFile(absPath, allowMissing)) {
    closeTabImmediate(idx);
    return false;
  }
  return true;
}

bool EditorBackend::openFileDialog() {
  TabSession *cur = activeTab();
  const QString initialDir =
      (cur && !cur->filePath().isEmpty())
          ? QFileInfo(cur->filePath()).absolutePath()
          : (!m_workspaceRoot.isEmpty() ? m_workspaceRoot
                                        : QDir::currentPath());
  const QString title = uiStr(m_uiStrings, QStringLiteral("dlgOpenFile"),
                              QStringLiteral("Open File"));
  const QString txtLabel = uiStr(m_uiStrings, QStringLiteral("dlgFilterText"),
                                 QStringLiteral("Text Documents"));
  const QString allLabel = uiStr(m_uiStrings, QStringLiteral("dlgFilterAll"),
                                 QStringLiteral("All Files"));
  const QPointer<EditorBackend> self(this);
#if defined(Q_OS_WIN)
  const QString chosen =
      winPickFileDialog(false, title, initialDir, true, txtLabel, allLabel, 1,
                        nullptr);
#else
  const QString filters = buildDialogFilters(true, txtLabel, allLabel);
  const QString chosen =
      QFileDialog::getOpenFileName(nullptr, title, initialDir, filters);
#endif
  if (!self || chosen.isEmpty()) {
    return false;
  }
  return loadFile(chosen, false);
}

bool EditorBackend::openFolderDialog() {
  TabSession *cur = activeTab();
  const QString initialDir =
      !m_workspaceRoot.isEmpty()
          ? m_workspaceRoot
          : ((cur && !cur->filePath().isEmpty())
                 ? QFileInfo(cur->filePath()).absolutePath()
                 : QDir::currentPath());
  const QString title = uiStr(m_uiStrings, QStringLiteral("openFolderBtn"),
                              QStringLiteral("Open Folder"));
  const QPointer<EditorBackend> self(this);
#if defined(Q_OS_WIN)
  const QString chosen = winPickFolderDialog(title, initialDir);
#else
  const QString chosen = QFileDialog::getExistingDirectory(
      nullptr, title, initialDir,
      QFileDialog::ShowDirsOnly | QFileDialog::DontResolveSymlinks);
#endif
  if (!self || chosen.isEmpty()) {
    return false;
  }
  return openFolder(chosen);
}

bool EditorBackend::openFolder(const QString &path) {
  const QString absPath = normalizeFilePath(path);
  const QFileInfo info(absPath);
  if (!info.exists() || !info.isDir()) {
    return false;
  }
  m_workspaceRoot = absPath;
  m_expandedFolders.clear();
  rebuildFolderEntries();
  if (!m_sidebarOpen) {
    m_sidebarOpen = true;
    saveSettings();
    emit settingsChanged();
  }
  emit folderChanged();
  return true;
}

void EditorBackend::closeFolder() {
  if (m_workspaceRoot.isEmpty() && m_folderEntries.isEmpty()) {
    return;
  }
  m_workspaceRoot.clear();
  m_expandedFolders.clear();
  m_folderEntries.clear();
  emit folderChanged();
}

void EditorBackend::toggleFolderExpanded(const QString &dirPath) {
  if (dirPath.isEmpty()) {
    return;
  }
  if (m_expandedFolders.contains(dirPath)) {
    m_expandedFolders.remove(dirPath);
  } else {
    m_expandedFolders.insert(dirPath);
  }
  rebuildFolderEntries();
  emit folderChanged();
}

void EditorBackend::refreshFolder() {
  if (m_workspaceRoot.isEmpty()) {
    return;
  }
  rebuildFolderEntries();
  emit folderChanged();
}

bool EditorBackend::createFile(const QString &dirPath, const QString &name) {
  const QString cleanName = name.trimmed();
  if (!isValidEntryName(cleanName)) {
    emit errorOccurred(QStringLiteral("Failed to create file"),
                       QStringLiteral("Invalid file name."));
    return false;
  }
  const QString baseDir = normalizeFilePath(dirPath.isEmpty() ? m_workspaceRoot : dirPath);
  const QFileInfo dirInfo(baseDir);
  if (baseDir.isEmpty() || !dirInfo.exists() || !dirInfo.isDir()) {
    emit errorOccurred(QStringLiteral("Failed to create file"),
                       QStringLiteral("Target folder does not exist."));
    return false;
  }
  const QString targetPath = QDir(baseDir).filePath(cleanName);
  if (existsOrSymlink(targetPath)) {
    emit errorOccurred(QStringLiteral("Failed to create file"),
                       QStringLiteral("File already exists: %1").arg(cleanName));
    return false;
  }
  QFile f(targetPath);
  if (!f.open(QIODevice::WriteOnly)) {
    emit errorOccurred(QStringLiteral("Failed to create file"), f.errorString());
    return false;
  }
  f.close();
  if (!m_workspaceRoot.isEmpty() && isSameOrChildPath(baseDir, m_workspaceRoot)) {
    if (baseDir != m_workspaceRoot) {
      m_expandedFolders.insert(baseDir);
    }
    rebuildFolderEntries();
    emit folderChanged();
  }
  loadFile(targetPath, false);
  return true;
}

bool EditorBackend::createFolder(const QString &parentDir, const QString &name) {
  const QString cleanName = name.trimmed();
  if (!isValidEntryName(cleanName)) {
    emit errorOccurred(QStringLiteral("Failed to create folder"),
                       QStringLiteral("Invalid folder name."));
    return false;
  }
  const QString baseDir = normalizeFilePath(parentDir.isEmpty() ? m_workspaceRoot : parentDir);
  const QFileInfo dirInfo(baseDir);
  if (baseDir.isEmpty() || !dirInfo.exists() || !dirInfo.isDir()) {
    emit errorOccurred(QStringLiteral("Failed to create folder"),
                       QStringLiteral("Target folder does not exist."));
    return false;
  }
  const QString targetPath = QDir(baseDir).filePath(cleanName);
  if (existsOrSymlink(targetPath)) {
    emit errorOccurred(QStringLiteral("Failed to create folder"),
                       QStringLiteral("Folder already exists: %1").arg(cleanName));
    return false;
  }
  if (!QDir(baseDir).mkdir(cleanName)) {
    emit errorOccurred(QStringLiteral("Failed to create folder"),
                       QStringLiteral("Unable to create folder: %1").arg(cleanName));
    return false;
  }
  if (!m_workspaceRoot.isEmpty() && isSameOrChildPath(baseDir, m_workspaceRoot)) {
    if (baseDir != m_workspaceRoot) {
      m_expandedFolders.insert(baseDir);
    }
    rebuildFolderEntries();
    emit folderChanged();
  }
  return true;
}

bool EditorBackend::renameEntry(const QString &oldPath, const QString &newName) {
  const QString cleanName = newName.trimmed();
  if (!isValidEntryName(cleanName)) {
    emit errorOccurred(QStringLiteral("Failed to rename"),
                       QStringLiteral("Invalid name."));
    return false;
  }
  const QString absOld = normalizeFilePath(oldPath);
  const QFileInfo oldInfo(absOld);
  if (absOld.isEmpty() || (!oldInfo.exists() && !oldInfo.isSymLink())) {
    emit errorOccurred(QStringLiteral("Failed to rename"),
                       QStringLiteral("Item does not exist."));
    return false;
  }
  const QString parentDir = oldInfo.absolutePath();
  const QString absNew = QDir(parentDir).filePath(cleanName);
  if (absOld == absNew) {
    return true;
  }
  const bool caseOnlyWin =
#if defined(Q_OS_WIN)
      absOld.compare(absNew, Qt::CaseInsensitive) == 0;
#else
      false;
#endif
  if (!caseOnlyWin && (QFileInfo::exists(absNew) || QFileInfo(absNew).isSymLink())) {
    emit errorOccurred(QStringLiteral("Failed to rename"),
                       QStringLiteral("Target already exists: %1").arg(cleanName));
    return false;
  }
  const bool wasDir = oldInfo.isDir();
  if (!QDir().rename(absOld, absNew)) {
    emit errorOccurred(QStringLiteral("Failed to rename"),
                       QStringLiteral("Unable to rename: %1").arg(oldInfo.fileName()));
    return false;
  }

  bool activeUpdated = false;
  const auto &tabs = m_tabModel.tabs();
  for (int i = 0; i < tabs.size(); ++i) {
    TabSession *tab = tabs.at(i);
    const QString tp = tab->filePath();
    if (tp.isEmpty()) {
      continue;
    }
    if (!wasDir && samePath(tp, absOld)) {
      tab->updateFilePath(absNew);
      if (i == m_activeTabIndex) {
        activeUpdated = true;
      }
    } else if (wasDir && isSameOrChildPath(tp, absOld)) {
      const QString rel = tp.mid(absOld.length());
      tab->updateFilePath(absNew + rel);
      if (i == m_activeTabIndex) {
        activeUpdated = true;
      }
    }
  }

  if (wasDir) {
    QSet<QString> nextExpanded;
    for (const QString &exp : std::as_const(m_expandedFolders)) {
      if (isSameOrChildPath(exp, absOld)) {
        nextExpanded.insert(absNew + exp.mid(absOld.length()));
      } else {
        nextExpanded.insert(exp);
      }
    }
    m_expandedFolders = std::move(nextExpanded);
    if (samePath(m_workspaceRoot, absOld)) {
      m_workspaceRoot = absNew;
    }
  }

  if (!m_workspaceRoot.isEmpty()) {
    rebuildFolderEntries();
    emit folderChanged();
  }
  if (activeUpdated) {
    emit activeTabChanged();
    emit languageChanged();
  }
  return true;
}

bool EditorBackend::deleteEntry(const QString &path) {
  const QString abs = normalizeFilePath(path);
  const QFileInfo fi(abs);
  if (abs.isEmpty() || (!fi.exists() && !fi.isSymLink())) {
    emit errorOccurred(QStringLiteral("Failed to delete"),
                       QStringLiteral("Item does not exist."));
    return false;
  }
  const bool isRealDir = fi.isDir() && !fi.isSymLink();
  const bool isDirLike = fi.isDir();
  bool ok = false;
  QString errMsg;
  if (m_deleteMode == DeletePermanent) {
    if (isRealDir) {
      ok = QDir(abs).removeRecursively();
      if (!ok) {
        errMsg = QStringLiteral("Unable to permanently delete folder: %1").arg(fi.fileName());
      }
    } else {
      QFile f(abs);
      ok = f.remove();
      if (!ok) {
        errMsg = f.errorString();
      }
    }
  } else {
    ok = QFile::moveToTrash(abs);
    if (!ok) {
      errMsg = QStringLiteral("Unable to move to Trash: %1").arg(fi.fileName());
    }
  }
  if (!ok) {
    emit errorOccurred(QStringLiteral("Failed to delete"), errMsg);
    return false;
  }

  for (int i = m_tabModel.count() - 1; i >= 0; --i) {
    TabSession *tab = m_tabModel.at(i);
    const QString tp = tab ? tab->filePath() : QString();
    if (!tp.isEmpty() && (samePath(tp, abs) || (isDirLike && isSameOrChildPath(tp, abs)))) {
      closeTabImmediate(i);
    }
  }

  if (isDirLike) {
    QSet<QString> nextExpanded;
    for (const QString &exp : std::as_const(m_expandedFolders)) {
      if (!isSameOrChildPath(exp, abs)) {
        nextExpanded.insert(exp);
      }
    }
    m_expandedFolders = std::move(nextExpanded);
  }

  if (samePath(abs, m_workspaceRoot)) {
    closeFolder();
  } else if (!m_workspaceRoot.isEmpty()) {
    rebuildFolderEntries();
    emit folderChanged();
  }
  return true;
}

void EditorBackend::copyToClipboard(const QString &text) const {
  if (QClipboard *cb = QGuiApplication::clipboard()) {
    cb->setText(text);
  }
}

void EditorBackend::revealInFileManager(const QString &path) const {
  const QString abs = normalizeFilePath(path);
  if (abs.isEmpty()) {
    return;
  }
  const QFileInfo fi(abs);
  const QString dirPath = fi.isDir() ? fi.absoluteFilePath() : fi.absolutePath();
  QDesktopServices::openUrl(QUrl::fromLocalFile(dirPath));
}

void EditorBackend::rebuildFolderEntries() {
  m_folderEntries.clear();
  if (m_workspaceRoot.isEmpty()) {
    return;
  }
  int budget = 2500;
  collectFolderLevel(m_workspaceRoot, 0, budget);
}

void EditorBackend::collectFolderLevel(const QString &dirPath, int depth,
                                       int &budget) {
  if (budget <= 0 || depth > 16) {
    return;
  }
  const QDir dir(dirPath);
  const QFileInfoList entries =
      dir.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden,
                        QDir::DirsFirst | QDir::IgnoreCase | QDir::Name);
  for (const QFileInfo &fi : entries) {
    if (budget <= 0) {
      break;
    }
    const QString name = fi.fileName();
    if (name == QStringLiteral(".git")) {
      continue;
    }
    const bool isDir = fi.isDir();
    const QString abs = fi.absoluteFilePath();
    const bool expanded = isDir && m_expandedFolders.contains(abs);

    QVariantMap item;
    item.insert(QStringLiteral("path"), abs);
    item.insert(QStringLiteral("name"), name);
    item.insert(QStringLiteral("isDir"), isDir);
    item.insert(QStringLiteral("depth"), depth);
    item.insert(QStringLiteral("expanded"), expanded);
    m_folderEntries.append(item);
    --budget;

    if (expanded) {
      collectFolderLevel(abs, depth + 1, budget);
    }
  }
}

bool EditorBackend::saveFile(int index) {
  TabSession *tab = tabAtOrActive(index);
  if (!tab) {
    return false;
  }
  if (tab->filePath().isEmpty()) {
    return saveFileAsDialog(index);
  }
  if (m_sqlFormatOnSave) {
    tab->formatSqlKeywords(true);
  }
  if (tab->writeToFile(tab->filePath())) {
    emit fileSaved(m_tabModel.indexOf(tab));
    return true;
  }
  return false;
}

bool EditorBackend::saveFileAsDialog(int index) {
  TabSession *tab = tabAtOrActive(index);
  if (!tab) {
    return false;
  }
  const QString title = uiStr(m_uiStrings, QStringLiteral("dlgSaveFile"),
                              QStringLiteral("Save File"));
  const QString txtLabel = uiStr(m_uiStrings, QStringLiteral("dlgFilterText"),
                                 QStringLiteral("Text Documents"));
  const QString allLabel = uiStr(m_uiStrings, QStringLiteral("dlgFilterAll"),
                                 QStringLiteral("All Files"));
  const QString untitledBase = uiStr(m_uiStrings, QStringLiteral("untitled"),
                                     QStringLiteral("Untitled"));

  const QString allFilter = allLabel + QStringLiteral(" (*)");

  const bool hasPath = !tab->filePath().isEmpty();
  const FileFormatEntry *langEntry = entryForLanguageId(tab->effectiveLanguageId());
  const QString initial =
      hasPath ? tab->filePath()
              : QDir(!m_workspaceRoot.isEmpty() ? m_workspaceRoot
                                                : QDir::currentPath())
                    .filePath(untitledBase + QLatin1Char('.') +
                              QLatin1String(langEntry->defaultExt));

  QString selectedFilter = allFilter;
  unsigned int filterIdx1Based =
      static_cast<unsigned int>(sizeof(kFileFormats) / sizeof(kFileFormats[0])) + 1;
  if (!hasPath) {
    selectedFilter = filterStringForEntry(*langEntry, txtLabel);
    filterIdx1Based = static_cast<unsigned int>(langEntry - kFileFormats) + 1;
  } else {
    const QString suffix = QFileInfo(initial).suffix();
    for (size_t fi = 0; fi < sizeof(kFileFormats) / sizeof(kFileFormats[0]);
         ++fi) {
      const QString candidate = filterStringForEntry(kFileFormats[fi], txtLabel);
      if (filterMatchesSuffix(candidate, suffix)) {
        selectedFilter = candidate;
        filterIdx1Based = static_cast<unsigned int>(fi) + 1;
        break;
      }
    }
  }

  const QPointer<EditorBackend> self(this);
  const QPointer<TabSession> tabGuard(tab);
#if defined(Q_OS_WIN)
  QString chosen = winPickFileDialog(true, title, initial, false, txtLabel,
                                     allLabel, filterIdx1Based, &selectedFilter);
#else
  (void)filterIdx1Based;
  const QString filters = buildDialogFilters(false, txtLabel, allLabel);
  QString chosen = QFileDialog::getSaveFileName(nullptr, title, initial,
                                                filters, &selectedFilter);
#endif
  if (!self || !tabGuard || chosen.isEmpty()) {
    return false;
  }
  const QString withSuffix =
      applySaveFilterSuffix(chosen, selectedFilter, txtLabel);
  if (withSuffix != chosen && existsOrSymlink(withSuffix)) {
    const QString promptTmpl =
        uiStr(m_uiStrings, QStringLiteral("dlgReplacePrompt"),
              QStringLiteral("%1 already exists.\nDo you want to replace it?"));
    const QString msg = promptTmpl.arg(QFileInfo(withSuffix).fileName());
#if defined(Q_OS_WIN)
    if (MessageBoxW(GetActiveWindow(), reinterpret_cast<LPCWSTR>(msg.utf16()),
                    reinterpret_cast<LPCWSTR>(title.utf16()),
                    MB_YESNO | MB_ICONQUESTION | MB_DEFBUTTON2) != IDYES) {
      return false;
    }
#else
    const QString replaceText = uiStr(m_uiStrings, QStringLiteral("replaceBtn"),
                                      QStringLiteral("Replace"));
    const QString cancelText = uiStr(m_uiStrings, QStringLiteral("btnCancel"),
                                     QStringLiteral("Cancel"));
    QMessageBox box(QMessageBox::Question, title, msg);
    QPushButton *replaceBtn =
        box.addButton(replaceText, QMessageBox::AcceptRole);
    QPushButton *cancelBtn = box.addButton(cancelText, QMessageBox::RejectRole);
    box.setDefaultButton(cancelBtn);
    box.exec();
    if (!self || !tabGuard || box.clickedButton() != replaceBtn) {
      return false;
    }
#endif
  }
  chosen = withSuffix;
  if (m_sqlFormatOnSave) {
    tabGuard->formatSqlKeywords(true);
  }
  if (tabGuard->writeToFile(chosen)) {
    emit fileSaved(m_tabModel.indexOf(tabGuard));
    return true;
  }
  return false;
}

void EditorBackend::discardTabChanges(int index) {
  if (TabSession *tab = tabAtOrActive(index)) {
    tab->discardChanges();
  }
}

void EditorBackend::setInitialFiles(const QStringList &paths) {
  if (paths.isEmpty()) {
    return;
  }
  for (const QString &p : paths) {
    const QString abs = normalizeFilePath(p);
    if (QFileInfo(abs).isDir()) {
      openFolder(abs);
      continue;
    }
    if (findOpenTabByPath(abs) >= 0) {
      continue;
    }
    if (m_tabModel.count() == 1 && m_tabModel.at(0)->isPristineUntitled()) {
      m_tabModel.at(0)->loadFile(abs, true);
    } else {
      newTab(abs);
    }
  }
  setActiveTabIndex(0);
}

void EditorBackend::openExternalFiles(const QStringList &paths) {
  for (const QString &p : paths) {
    if (!p.isEmpty()) {
      loadFile(p, true);
    }
  }
  emit activateWindowRequested();
}

bool EditorBackend::eventFilter(QObject *watched, QEvent *event) {
  if (watched == QCoreApplication::instance() &&
      (event->type() == QEvent::ApplicationPaletteChange ||
       event->type() == QEvent::ThemeChange)) {
    onSystemColorSchemeChanged();
  }
  return QObject::eventFilter(watched, event);
}

void EditorBackend::onSystemColorSchemeChanged() {
  if (m_themeMode == ThemeSystem) {
    const QVariantMap oldTheme = m_theme;
    const bool oldDark = m_effectiveDark;
    rebuildThemePalette();
    if (m_theme != oldTheme || m_effectiveDark != oldDark) {
      propagateThemeAndSyntax();
      emit themeChanged();
    }
  }
}

void EditorBackend::onThemeFilesChanged() {
  if (m_themeMode == ThemeSystem) {
    const QVariantMap oldTheme = m_theme;
    const bool oldDark = m_effectiveDark;
    rebuildThemePalette();
    updateThemeWatches();
    if (m_theme != oldTheme || m_effectiveDark != oldDark) {
      propagateThemeAndSyntax();
      emit themeChanged();
    }
  }
}

void EditorBackend::propagateThemeAndSyntax() {
  const auto &tabs = m_tabModel.tabs();
  for (TabSession *tab : tabs) {
    tab->setSyntaxEnabled(m_syntaxEnabled);
    tab->setSqlAutoUppercase(m_sqlAutoUppercase);
  }
}

void EditorBackend::loadSettings() {
  const QString cfgDir =
      QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
  const QString iniPath =
      QDir(cfgDir).filePath(QStringLiteral("nulla/settings.ini"));
  QSettings s(iniPath, QSettings::IniFormat);
  s.beginGroup(QStringLiteral("editor"));
  m_showLineNumbers = s.value(QStringLiteral("line_numbers"), true).toBool();
  m_showIndentGuides = s.value(QStringLiteral("indent_guides"), true).toBool();
  m_wordWrap = s.value(QStringLiteral("word_wrap"), false).toBool();
  m_sqlFormatOnSave = s.value(QStringLiteral("sql_format_on_save"), false).toBool();
  m_sqlAutoUppercase = s.value(QStringLiteral("sql_auto_uppercase"), false).toBool();
  const int mode = s.value(QStringLiteral("theme"), ThemeDark).toInt();
  m_themeMode =
      (mode >= ThemeSystem && mode <= ThemeCarbonNo8) ? mode : ThemeDark;
  const int radiusMode =
      s.value(QStringLiteral("corner_radius"), RadiusOriginal).toInt();
  m_cornerRadiusMode =
      (radiusMode >= RadiusOriginal && radiusMode <= RadiusSharp)
          ? radiusMode
          : RadiusOriginal;
  const int layout =
      s.value(QStringLiteral("layout_mode"), LayoutMinimal).toInt();
  m_layoutMode = (layout >= LayoutMinimal && layout <= LayoutExpanded)
                     ? layout
                     : LayoutMinimal;
  m_minimalCompact =
      s.value(QStringLiteral("minimal_compact"), false).toBool();
  m_sidebarOpen = s.value(QStringLiteral("sidebar_open"), true).toBool();
  m_sidebarWidth =
      qBound(140, s.value(QStringLiteral("sidebar_width"), 180).toInt(), 480);
  m_sidebarScalePercent =
      qBound(80, s.value(QStringLiteral("sidebar_scale"), 100).toInt(), 150);
  m_expandedIconSize =
      qBound(14, s.value(QStringLiteral("expanded_icon_size"), 18).toInt(), 28);
  const int delMode = s.value(QStringLiteral("delete_mode"), DeleteTrash).toInt();
  m_deleteMode = (delMode == DeletePermanent) ? DeletePermanent : DeleteTrash;
  m_confirmDelete = s.value(QStringLiteral("confirm_delete"), true).toBool();
  const int openMode =
      s.value(QStringLiteral("open_file_mode"), OpenInNewTab).toInt();
  m_openFileMode =
      (openMode == OpenInNewWindow) ? OpenInNewWindow : OpenInNewTab;
  m_syntaxEnabled = s.value(QStringLiteral("syntax"), true).toBool();
  m_zoomPercent = qBound(50, s.value(QStringLiteral("zoom"), 100).toInt(), 300);
  const QString lang =
      s.value(QStringLiteral("ui_language"), QStringLiteral("en")).toString();
  m_uiLanguage = m_translations.contains(lang) ? lang : QStringLiteral("en");
  const QString font =
      s.value(QStringLiteral("font_family")).toString().trimmed();
  if (!font.isEmpty() &&
      font.compare(m_monoFontFamily, Qt::CaseInsensitive) != 0) {
    const QStringList all = QFontDatabase::families();
    for (const QString &candidate : all) {
      if (candidate.compare(font, Qt::CaseInsensitive) == 0 &&
          QFontDatabase::isFixedPitch(candidate) &&
          !QFontDatabase::isPrivateFamily(candidate)) {
        m_monoFontFamily = candidate;
        break;
      }
    }
  }
  m_singleFont = s.value(QStringLiteral("single_font"), true).toBool();
  const QString uiFont =
      s.value(QStringLiteral("ui_font_family")).toString().trimmed();
  if (!uiFont.isEmpty() &&
      uiFont.compare(m_uiFontFamily, Qt::CaseInsensitive) != 0) {
    const QStringList all = QFontDatabase::families();
    for (const QString &candidate : all) {
      if (candidate.compare(uiFont, Qt::CaseInsensitive) == 0 &&
          !QFontDatabase::isPrivateFamily(candidate)) {
        m_uiFontFamily = candidate;
        break;
      }
    }
  }
  s.endGroup();
}

void EditorBackend::applyUiFont() const {
  const QString targetFamily =
      m_singleFont ? m_monoFontFamily : m_uiFontFamily;
  if (targetFamily.isEmpty()) {
    return;
  }
  QFont appFont = QGuiApplication::font();
  if (appFont.family() != targetFamily) {
    appFont.setFamily(targetFamily);
    QGuiApplication::setFont(appFont);
  }

  auto applyToObject = [&targetFamily](QObject *obj) {
    if (!obj || obj->inherits("NullaEditorView") ||
        obj->objectName() == QLatin1String("fontPreviewText")) {
      return;
    }
    const QMetaObject *mo = obj->metaObject();
    const int idx = mo->indexOfProperty("font");
    if (idx < 0) {
      return;
    }
    const QMetaProperty prop = mo->property(idx);
    if (!prop.isWritable() || prop.userType() != QMetaType::QFont) {
      return;
    }
    QFont f = prop.read(obj).value<QFont>();
    if (f.family() != targetFamily) {
      f.setFamily(targetFamily);
      prop.write(obj, f);
    }
  };

  const auto windows = QGuiApplication::topLevelWindows();
  for (QWindow *w : windows) {
    applyToObject(w);
    const auto children = w->findChildren<QObject *>();
    for (QObject *child : children) {
      applyToObject(child);
    }
  }
}

void EditorBackend::scheduleSaveSettings() {
  if (m_saveSettingsTimer) {
    m_saveSettingsTimer->start();
  }
}

void EditorBackend::saveSettings() {
  if (m_saveSettingsTimer) {
    m_saveSettingsTimer->stop();
  }
  const QString cfgDir =
      QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
  const QString iniPath =
      QDir(cfgDir).filePath(QStringLiteral("nulla/settings.ini"));
  QDir().mkpath(QFileInfo(iniPath).absolutePath());
  QSettings s(iniPath, QSettings::IniFormat);
  s.beginGroup(QStringLiteral("editor"));
  s.setValue(QStringLiteral("line_numbers"), m_showLineNumbers);
  s.setValue(QStringLiteral("indent_guides"), m_showIndentGuides);
  s.setValue(QStringLiteral("word_wrap"), m_wordWrap);
  s.setValue(QStringLiteral("sql_format_on_save"), m_sqlFormatOnSave);
  s.setValue(QStringLiteral("sql_auto_uppercase"), m_sqlAutoUppercase);
  s.setValue(QStringLiteral("theme"), m_themeMode);
  s.setValue(QStringLiteral("corner_radius"), m_cornerRadiusMode);
  s.setValue(QStringLiteral("layout_mode"), m_layoutMode);
  s.setValue(QStringLiteral("minimal_compact"), m_minimalCompact);
  s.setValue(QStringLiteral("sidebar_open"), m_sidebarOpen);
  s.setValue(QStringLiteral("sidebar_width"), m_sidebarWidth);
  s.setValue(QStringLiteral("sidebar_scale"), m_sidebarScalePercent);
  s.setValue(QStringLiteral("expanded_icon_size"), m_expandedIconSize);
  s.setValue(QStringLiteral("delete_mode"), m_deleteMode);
  s.setValue(QStringLiteral("confirm_delete"), m_confirmDelete);
  s.setValue(QStringLiteral("open_file_mode"), m_openFileMode);
  s.setValue(QStringLiteral("syntax"), m_syntaxEnabled);
  s.setValue(QStringLiteral("zoom"), m_zoomPercent);
  s.setValue(QStringLiteral("ui_language"), m_uiLanguage);
  s.setValue(QStringLiteral("single_font"), m_singleFont);
  s.setValue(QStringLiteral("font_family"), m_monoFontFamily);
  s.setValue(QStringLiteral("ui_font_family"),
             m_uiFontFamily == m_defaultUiFontFamily ? QString()
                                                     : m_uiFontFamily);
  s.endGroup();
  s.sync();
}
