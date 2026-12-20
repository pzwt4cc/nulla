#ifndef NULLA_EDITOR_BACKEND_H
#define NULLA_EDITOR_BACKEND_H

#include "tab_session.h"
#include "update_manager.h"

#include <QAbstractListModel>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>
#include <QtQml/qqmlregistration.h>

class QFileSystemWatcher;
class QTimer;

class TabModel : public QAbstractListModel {
  Q_OBJECT
  QML_ELEMENT
  QML_UNCREATABLE("Managed by EditorBackend")

public:
  enum Roles { SessionRole = Qt::UserRole + 1 };

  explicit TabModel(QObject *parent = nullptr);

  int rowCount(const QModelIndex &parent = QModelIndex()) const override;
  QVariant data(const QModelIndex &index,
                int role = Qt::DisplayRole) const override;
  QHash<int, QByteArray> roleNames() const override;

  int count() const { return m_tabs.size(); }
  TabSession *at(int index) const;
  int indexOf(TabSession *tab) const;
  void append(TabSession *tab);
  TabSession *takeAt(int index);
  void move(int from, int to);
  const QVector<TabSession *> &tabs() const { return m_tabs; }

private:
  QVector<TabSession *> m_tabs;
};

class EditorBackend : public QObject {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(TabModel *tabModel READ tabModel CONSTANT)
  Q_PROPERTY(int activeTabIndex READ activeTabIndex WRITE setActiveTabIndex
                 NOTIFY activeTabChanged)
  Q_PROPERTY(TabSession *activeTab READ activeTab NOTIFY activeTabChanged)
  Q_PROPERTY(int tabCount READ tabCount NOTIFY tabCountChanged)
  Q_PROPERTY(bool showLineNumbers READ showLineNumbers WRITE setShowLineNumbers
                 NOTIFY settingsChanged)
  Q_PROPERTY(bool showIndentGuides READ showIndentGuides WRITE
                 setShowIndentGuides NOTIFY settingsChanged)
  Q_PROPERTY(
      bool wordWrap READ wordWrap WRITE setWordWrap NOTIFY settingsChanged)
  Q_PROPERTY(bool sqlFormatOnSave READ sqlFormatOnSave WRITE setSqlFormatOnSave
                 NOTIFY settingsChanged)
  Q_PROPERTY(bool sqlAutoUppercase READ sqlAutoUppercase WRITE
                 setSqlAutoUppercase NOTIFY settingsChanged)
  Q_PROPERTY(
      int themeMode READ themeMode WRITE setThemeMode NOTIFY themeChanged)
  Q_PROPERTY(int cornerRadiusMode READ cornerRadiusMode WRITE
                 setCornerRadiusMode NOTIFY settingsChanged)
  Q_PROPERTY(
      int layoutMode READ layoutMode WRITE setLayoutMode NOTIFY settingsChanged)
  Q_PROPERTY(bool minimalCompact READ minimalCompact WRITE setMinimalCompact
                 NOTIFY settingsChanged)
  Q_PROPERTY(bool sidebarOpen READ sidebarOpen WRITE setSidebarOpen NOTIFY
                 settingsChanged)
  Q_PROPERTY(int sidebarWidth READ sidebarWidth WRITE setSidebarWidth NOTIFY
                 settingsChanged)
  Q_PROPERTY(int sidebarScalePercent READ sidebarScalePercent WRITE
                 setSidebarScalePercent NOTIFY settingsChanged)
  Q_PROPERTY(int expandedIconSize READ expandedIconSize WRITE
                 setExpandedIconSize NOTIFY settingsChanged)
  Q_PROPERTY(
      int deleteMode READ deleteMode WRITE setDeleteMode NOTIFY settingsChanged)
  Q_PROPERTY(bool confirmDelete READ confirmDelete WRITE setConfirmDelete NOTIFY
                 settingsChanged)
  Q_PROPERTY(int openFileMode READ openFileMode WRITE setOpenFileMode NOTIFY
                 settingsChanged)
  Q_PROPERTY(QString workspaceRoot READ workspaceRoot NOTIFY folderChanged)
  Q_PROPERTY(QString workspaceName READ workspaceName NOTIFY folderChanged)
  Q_PROPERTY(QVariantList folderEntries READ folderEntries NOTIFY folderChanged)
  Q_PROPERTY(bool effectiveDark READ effectiveDark NOTIFY themeChanged)
  Q_PROPERTY(QVariantMap theme READ theme NOTIFY themeChanged)
  Q_PROPERTY(bool syntaxEnabled READ syntaxEnabled WRITE setSyntaxEnabled NOTIFY
                 settingsChanged)
  Q_PROPERTY(QString languageId READ languageId WRITE setLanguageId NOTIFY
                 languageChanged)
  Q_PROPERTY(int zoomPercent READ zoomPercent WRITE setZoomPercent NOTIFY
                 settingsChanged)
  Q_PROPERTY(QVariantList languagesModel READ languagesModel CONSTANT)
  Q_PROPERTY(QString uiLanguage READ uiLanguage WRITE setUiLanguage NOTIFY
                 uiLanguageChanged)
  Q_PROPERTY(QVariantList uiLanguagesModel READ uiLanguagesModel CONSTANT)
  Q_PROPERTY(QVariantMap ui READ ui NOTIFY uiLanguageChanged)
  Q_PROPERTY(bool showWindowControls READ showWindowControls CONSTANT)
  Q_PROPERTY(QString monoFontFamily READ monoFontFamily WRITE setMonoFontFamily
                 NOTIFY settingsChanged)
  Q_PROPERTY(QStringList monoFontsModel READ monoFontsModel CONSTANT)
  Q_PROPERTY(QString uiFontFamily READ uiFontFamily WRITE setUiFontFamily NOTIFY
                 settingsChanged)
  Q_PROPERTY(QStringList uiFontsModel READ uiFontsModel CONSTANT)
  Q_PROPERTY(bool singleFont READ singleFont WRITE setSingleFont NOTIFY
                 settingsChanged)
  Q_PROPERTY(UpdateManager *updater READ updater CONSTANT)

public:
  enum ThemeMode {
    ThemeSystem = 0,
    ThemeLight = 1,
    ThemeDark = 2,
    ThemeGraphite = 3,
    ThemeCarbonNo8 = 4
  };
  Q_ENUM(ThemeMode)

  enum LayoutMode { LayoutMinimal = 0, LayoutExpanded = 1 };
  Q_ENUM(LayoutMode)

  enum CornerRadiusMode {
    RadiusOriginal = 0,
    RadiusSoft = 1,
    RadiusCrisp = 2,
    RadiusSharp = 3
  };
  Q_ENUM(CornerRadiusMode)

  enum DeleteMode { DeleteTrash = 0, DeletePermanent = 1 };
  Q_ENUM(DeleteMode)

  enum OpenFileMode { OpenInNewTab = 0, OpenInNewWindow = 1 };
  Q_ENUM(OpenFileMode)

  explicit EditorBackend(QObject *parent = nullptr);
  ~EditorBackend() override;

  bool eventFilter(QObject *watched, QEvent *event) override;

  TabModel *tabModel() { return &m_tabModel; }
  int activeTabIndex() const { return m_activeTabIndex; }
  TabSession *activeTab() const;
  int tabCount() const { return m_tabModel.count(); }

  bool showLineNumbers() const { return m_showLineNumbers; }
  bool showIndentGuides() const { return m_showIndentGuides; }
  bool wordWrap() const { return m_wordWrap; }
  bool sqlFormatOnSave() const { return m_sqlFormatOnSave; }
  bool sqlAutoUppercase() const { return m_sqlAutoUppercase; }
  int themeMode() const { return m_themeMode; }
  int cornerRadiusMode() const { return m_cornerRadiusMode; }
  int layoutMode() const { return m_layoutMode; }
  bool minimalCompact() const { return m_minimalCompact; }
  bool sidebarOpen() const { return m_sidebarOpen; }
  int sidebarWidth() const { return m_sidebarWidth; }
  int sidebarScalePercent() const { return m_sidebarScalePercent; }
  int expandedIconSize() const { return m_expandedIconSize; }
  int deleteMode() const { return m_deleteMode; }
  bool confirmDelete() const { return m_confirmDelete; }
  int openFileMode() const { return m_openFileMode; }
  QString workspaceRoot() const { return m_workspaceRoot; }
  QString workspaceName() const;
  QVariantList folderEntries() const { return m_folderEntries; }
  bool effectiveDark() const { return m_effectiveDark; }
  QVariantMap theme() const { return m_theme; }
  bool syntaxEnabled() const { return m_syntaxEnabled; }
  QString languageId() const;
  int zoomPercent() const { return m_zoomPercent; }
  QVariantList languagesModel() const;
  QString uiLanguage() const { return m_uiLanguage; }
  QVariantList uiLanguagesModel() const { return m_uiLanguagesModel; }
  QVariantMap ui() const { return m_uiStrings; }
  bool showWindowControls() const { return m_showWindowControls; }
  QString monoFontFamily() const { return m_monoFontFamily; }
  QStringList monoFontsModel() const;
  QString uiFontFamily() const { return m_uiFontFamily; }
  QStringList uiFontsModel() const;
  bool singleFont() const { return m_singleFont; }
  UpdateManager *updater() const { return m_updater; }

  void setActiveTabIndex(int index);
  void setShowLineNumbers(bool show);
  void setShowIndentGuides(bool show);
  void setWordWrap(bool wrap);
  void setSqlFormatOnSave(bool enabled);
  void setSqlAutoUppercase(bool enabled);
  void setThemeMode(int mode);
  void setCornerRadiusMode(int mode);
  void setLayoutMode(int mode);
  void setMinimalCompact(bool compact);
  void setSidebarOpen(bool open);
  void setSidebarWidth(int width);
  void setSidebarScalePercent(int percent);
  void setExpandedIconSize(int size);
  void setDeleteMode(int mode);
  void setConfirmDelete(bool confirm);
  void setOpenFileMode(int mode);
  void setSyntaxEnabled(bool enabled);
  void setLanguageId(const QString &id);
  void setZoomPercent(int percent);
  void setUiLanguage(const QString &lang);
  void setMonoFontFamily(const QString &family);
  void setUiFontFamily(const QString &family);
  void setSingleFont(bool single);

  Q_INVOKABLE void zoomIn();
  Q_INVOKABLE void zoomOut();
  Q_INVOKABLE void zoomReset();
  Q_INVOKABLE void sidebarScaleIn();
  Q_INVOKABLE void sidebarScaleOut();
  Q_INVOKABLE void sidebarScaleReset();

  Q_INVOKABLE int newTab(const QString &initialFilePath = QString());
  Q_INVOKABLE void activateTab(int index);
  Q_INVOKABLE void nextTab();
  Q_INVOKABLE void prevTab();
  Q_INVOKABLE void moveTab(int from, int to);
  Q_INVOKABLE int indexOfTab(QObject *session) const;
  Q_INVOKABLE void closeTabImmediate(int index);
  Q_INVOKABLE bool isTabModified(int index) const;
  Q_INVOKABLE bool isActivePristineUntitled() const;
  Q_INVOKABLE QString tabFileName(int index) const;
  Q_INVOKABLE int firstModifiedTabIndex() const;

  Q_INVOKABLE bool loadFile(const QString &path, bool allowMissing = false);
  Q_INVOKABLE bool openFileDialog();
  Q_INVOKABLE bool openFolderDialog();
  Q_INVOKABLE bool openFolder(const QString &path);
  Q_INVOKABLE void closeFolder();
  Q_INVOKABLE void toggleFolderExpanded(const QString &dirPath);
  Q_INVOKABLE void refreshFolder();
  Q_INVOKABLE bool createFile(const QString &dirPath, const QString &name);
  Q_INVOKABLE bool createFolder(const QString &parentDir, const QString &name);
  Q_INVOKABLE bool renameEntry(const QString &oldPath, const QString &newName);
  Q_INVOKABLE bool deleteEntry(const QString &path);
  Q_INVOKABLE void copyToClipboard(const QString &text) const;
  Q_INVOKABLE void revealInFileManager(const QString &path) const;
  Q_INVOKABLE bool saveFile(int index = -1);
  Q_INVOKABLE bool saveFileAsDialog(int index = -1);
  Q_INVOKABLE void discardTabChanges(int index = -1);
  Q_INVOKABLE void setInitialFiles(const QStringList &paths);
  Q_INVOKABLE void openExternalFiles(const QStringList &paths);

signals:
  void activeTabChanged();
  void tabCountChanged();
  void settingsChanged();
  void folderChanged();
  void themeChanged();
  void languageChanged();
  void uiLanguageChanged();
  void fileSaved(int index);
  void errorOccurred(const QString &title, const QString &message);
  void activateWindowRequested();

private slots:
  void onSystemColorSchemeChanged();
  void onThemeFilesChanged();

private:
  TabSession *createSession();
  TabSession *tabAtOrActive(int index) const;
  int findOpenTabByPath(const QString &absPath) const;
  void rebuildFolderEntries();
  void collectFolderLevel(const QString &dirPath, int depth, int &budget);
  void propagateThemeAndSyntax();
  void rebuildThemePalette();
  void updateThemeWatches();
  void initTranslations();
  void applyUiLanguageStrings();
  void loadSettings();
  void scheduleSaveSettings();
  void saveSettings();
  void applyUiFont() const;
  void ensureMonoFontsLoaded() const;
  void ensureUiFontsLoaded() const;

  TabModel m_tabModel;
  int m_activeTabIndex = 0;

  bool m_showLineNumbers = true;
  bool m_showIndentGuides = true;
  bool m_wordWrap = false;
  bool m_sqlFormatOnSave = false;
  bool m_sqlAutoUppercase = false;
  int m_themeMode = ThemeDark;
  int m_cornerRadiusMode = RadiusOriginal;
  int m_layoutMode = LayoutMinimal;
  bool m_minimalCompact = false;
  bool m_sidebarOpen = true;
  int m_sidebarWidth = 180;
  int m_sidebarScalePercent = 100;
  int m_expandedIconSize = 18;
  int m_deleteMode = DeleteTrash;
  bool m_confirmDelete = true;
  int m_openFileMode = OpenInNewTab;
  QString m_workspaceRoot;
  QSet<QString> m_expandedFolders;
  QVariantList m_folderEntries;
  bool m_effectiveDark = true;
  QVariantMap m_theme;
  bool m_syntaxEnabled = true;
  int m_zoomPercent = 100;
  QString m_uiLanguage = QStringLiteral("en");
  QHash<QString, QVariantMap> m_translations;
  QVariantList m_uiLanguagesModel;
  QVariantMap m_uiStrings;
  bool m_showWindowControls = false;
  QString m_monoFontFamily;
  mutable QStringList m_monoFontsModel;
  mutable bool m_monoFontsLoaded = false;
  QString m_defaultUiFontFamily;
  QString m_uiFontFamily;
  mutable QStringList m_uiFontsModel;
  mutable bool m_uiFontsLoaded = false;
  bool m_singleFont = true;
  QFileSystemWatcher *m_themeWatcher = nullptr;
  QTimer *m_themeReloadTimer = nullptr;
  QTimer *m_saveSettingsTimer = nullptr;
  QStringList m_watchedThemeFiles;
  UpdateManager *m_updater = nullptr;
};

#endif
