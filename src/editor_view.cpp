#include "editor_view.h"

#include "tab_session.h"

#include <QClipboard>
#include <QCursor>
#include <QFocusEvent>
#include <QGuiApplication>
#include <QInputMethodEvent>
#include <QKeyEvent>
#include <QMetaObject>
#include <QMouseEvent>
#include <QPainter>
#include <QPen>
#include <QtMath>

#include <algorithm>
#include <cmath>

namespace {

constexpr qreal kPadLeft = 10.0;
constexpr qreal kPadTop = 8.0;
constexpr qreal kScrollPadRight = 20.0;
constexpr qreal kScrollPadBottom = 16.0;

bool isZeroWidthCodePoint(uint32_t cp) {
  return (cp >= 0x0300 && cp <= 0x036F) || (cp >= 0x0483 && cp <= 0x0489) ||
         (cp >= 0x1AB0 && cp <= 0x1AFF) || (cp >= 0x1DC0 && cp <= 0x1DFF) ||
         (cp >= 0x200B && cp <= 0x200F) || (cp >= 0x202A && cp <= 0x202E) ||
         (cp >= 0x2060 && cp <= 0x206F) || (cp >= 0x20D0 && cp <= 0x20FF) ||
         (cp >= 0xFE00 && cp <= 0xFE0F) || (cp >= 0xFE20 && cp <= 0xFE2F) ||
         cp == 0xFEFF || (cp >= 0xE0100 && cp <= 0xE01EF);
}

bool isWideCodePoint(uint32_t cp) {
  return (cp >= 0x1100 && cp <= 0x115F) || (cp >= 0x2E80 && cp <= 0x303E) ||
         (cp >= 0x3040 && cp <= 0xA4CF) || (cp >= 0xAC00 && cp <= 0xD7A3) ||
         (cp >= 0xF900 && cp <= 0xFAFF) || (cp >= 0xFE10 && cp <= 0xFE6F) ||
         (cp >= 0xFF00 && cp <= 0xFF60) || (cp >= 0x1F300 && cp <= 0x1FAFF) ||
         (cp >= 0x20000 && cp <= 0x3FFFF);
}

size_t utf8VisWidth(const char *s, size_t len, size_t startVisCol) {
  size_t col = startVisCol;
  size_t i = 0;
  while (i < len) {
    const unsigned char b = static_cast<unsigned char>(s[i]);
    if (b < 0x80) {
      if (b == '\t') {
        col += 4 - (col % 4);
      } else if (b >= 0x20 && b != 0x7F) {
        col += 1;
      }
      i += 1;
    } else {
      uint32_t cp = 0xFFFD;
      size_t step = 1;
      if ((b & 0xE0) == 0xC0 && i + 1 < len &&
          (static_cast<unsigned char>(s[i + 1]) & 0xC0) == 0x80) {
        cp = ((b & 0x1F) << 6) | (static_cast<unsigned char>(s[i + 1]) & 0x3F);
        step = 2;
      } else if ((b & 0xF0) == 0xE0 && i + 2 < len &&
                 (static_cast<unsigned char>(s[i + 1]) & 0xC0) == 0x80 &&
                 (static_cast<unsigned char>(s[i + 2]) & 0xC0) == 0x80) {
        cp = ((b & 0x0F) << 12) |
             ((static_cast<unsigned char>(s[i + 1]) & 0x3F) << 6) |
             (static_cast<unsigned char>(s[i + 2]) & 0x3F);
        step = 3;
      } else if ((b & 0xF8) == 0xF0 && i + 3 < len &&
                 (static_cast<unsigned char>(s[i + 1]) & 0xC0) == 0x80 &&
                 (static_cast<unsigned char>(s[i + 2]) & 0xC0) == 0x80 &&
                 (static_cast<unsigned char>(s[i + 3]) & 0xC0) == 0x80) {
        cp = ((b & 0x07) << 18) |
             ((static_cast<unsigned char>(s[i + 1]) & 0x3F) << 12) |
             ((static_cast<unsigned char>(s[i + 2]) & 0x3F) << 6) |
             (static_cast<unsigned char>(s[i + 3]) & 0x3F);
        step = 4;
      }
      if (!isZeroWidthCodePoint(cp)) {
        col += isWideCodePoint(cp) ? 2 : 1;
      }
      i += step;
    }
  }
  return col - startVisCol;
}

size_t utf8PrefixVisCol(const uint8_t *lineData, size_t lineLen, size_t byteOff,
                        size_t startVisCol) {
  const size_t n = std::min(byteOff, lineLen);
  return startVisCol +
         utf8VisWidth(reinterpret_cast<const char *>(lineData), n, startVisCol);
}

bool isRussianShortcutKey(int key) {
  switch (key) {
  case 0x0410:
  case 0x0430:
  case 0x0411:
  case 0x0431:
  case 0x0412:
  case 0x0432:
  case 0x0414:
  case 0x0434:
  case 0x0415:
  case 0x0435:
  case 0x0419:
  case 0x0439:
  case 0x041B:
  case 0x043B:
  case 0x041C:
  case 0x043C:
  case 0x041D:
  case 0x043D:
  case 0x041F:
  case 0x043F:
  case 0x0420:
  case 0x0440:
  case 0x0421:
  case 0x0441:
  case 0x0422:
  case 0x0442:
  case 0x0424:
  case 0x0444:
  case 0x0426:
  case 0x0446:
  case 0x0427:
  case 0x0447:
  case 0x0429:
  case 0x0449:
  case 0x042B:
  case 0x044B:
  case 0x042F:
  case 0x044F:
    return true;
  default:
    return false;
  }
}

} // namespace

NullaEditorView::NullaEditorView(QQuickItem *parent)
    : QQuickPaintedItem(parent), m_metrics(m_font) {
  setFlag(QQuickItem::ItemIsFocusScope, false);
  setFlag(QQuickItem::ItemAcceptsInputMethod, true);
  setFocus(true);
  setAcceptedMouseButtons(Qt::LeftButton | Qt::RightButton | Qt::MiddleButton);
  setCursor(Qt::IBeamCursor);
  setClip(true);
  setOpaquePainting(false);
  setSmooth(false);

  m_blinkTimer.setInterval(530);
  connect(&m_blinkTimer, &QTimer::timeout, this, &NullaEditorView::onBlink);

  m_autoScrollTimer.setInterval(40);
  connect(&m_autoScrollTimer, &QTimer::timeout, this,
          &NullaEditorView::onAutoScroll);

  m_wrapResizeTimer.setSingleShot(true);
  m_wrapResizeTimer.setInterval(35);
  connect(&m_wrapResizeTimer, &QTimer::timeout, this,
          &NullaEditorView::onWrapResizeTimeout);

  updateTokenColors();
  updateMetrics();
  updateGutterWidth();
}

NullaEditorView::~NullaEditorView() {
  m_blinkTimer.stop();
  m_autoScrollTimer.stop();
  m_wrapResizeTimer.stop();
}

void NullaEditorView::setSession(TabSession *s) {
  if (m_session == s) {
    return;
  }
  if (m_session) {
    disconnect(m_session, nullptr, this, nullptr);
  }
  m_session = s;
  m_preedit.clear();
  m_preeditCursor = 0;
  updatePreeditOffset();
  m_dragging = false;
  m_autoScrollTimer.stop();

  if (m_session) {
    connect(m_session, &TabSession::contentChanged, this,
            &NullaEditorView::onContentChanged);
    connect(m_session, &TabSession::selectionChanged, this,
            &NullaEditorView::onSelectionChanged);
    connect(m_session, &TabSession::documentLoaded, this,
            &NullaEditorView::onContentChanged);
    connect(m_session, &TabSession::maxLineColumnsChanged, this,
            &NullaEditorView::onMaxColumnsChanged);
  }

  m_gutterDigits = -1;
  updateGutterWidth();
  m_wrapResizeTimer.stop();
  m_cachedWrapCols = rawWrapCols();
  updateContentSize();
  syncCursor();
  emit sessionChanged();
  update();
}

void NullaEditorView::setFont(const QFont &f) {
  if (m_font == f) {
    return;
  }
  m_font = f;
  updateMetrics();
  m_gutterDigits = -1;
  updateGutterWidth();
  m_wrapResizeTimer.stop();
  m_cachedWrapCols = rawWrapCols();
  updateContentSize();
  syncCursor();
  emit metricsChanged();
  update();
}

void NullaEditorView::setDarkMode(bool v) {
  if (m_darkMode == v) {
    return;
  }
  m_darkMode = v;
  updateTokenColors();
  emit appearanceChanged();
  update();
}

void NullaEditorView::setShowLineNumbers(bool v) {
  if (m_showLineNumbers == v) {
    return;
  }
  m_showLineNumbers = v;
  if (m_wordWrap) {
    m_wrapResizeTimer.stop();
    m_cachedWrapCols = rawWrapCols();
    updateContentSize();
  }
  emit metricsChanged();
  syncCursor();
  update();
}

void NullaEditorView::setShowIndentGuides(bool v) {
  if (m_showIndentGuides == v) {
    return;
  }
  m_showIndentGuides = v;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setWordWrap(bool v) {
  if (m_wordWrap == v) {
    return;
  }
  m_wordWrap = v;
  m_wrapResizeTimer.stop();
  m_cachedWrapCols = rawWrapCols();
  updateContentSize();
  syncCursor();
  emit metricsChanged();
  update();
}

void NullaEditorView::setSearchQuery(const QString &q) {
  if (m_searchQuery == q) {
    return;
  }
  m_searchQuery = q;
  m_searchQueryUtf8 = (!q.isEmpty() && !q.contains(QLatin1Char('\n')))
                          ? q.toUtf8()
                          : QByteArray();
  emit appearanceChanged();
  update();
}

void NullaEditorView::setSearchCaseSensitive(bool cs) {
  if (m_searchCaseSensitive == cs) {
    return;
  }
  m_searchCaseSensitive = cs;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setSearchMatchColor(const QColor &c) {
  if (m_searchMatchColor == c) {
    return;
  }
  m_searchMatchColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setSearchMatchActiveColor(const QColor &c) {
  if (m_searchMatchActiveColor == c) {
    return;
  }
  m_searchMatchActiveColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setBracketMatchColor(const QColor &c) {
  if (m_bracketMatchColor == c) {
    return;
  }
  m_bracketMatchColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setContentX(qreal v) {
  if (qFuzzyCompare(m_contentX + 1.0, v + 1.0)) {
    return;
  }
  m_contentX = v;
  syncCursor();
  emit scrollChanged();
  update();
}

void NullaEditorView::setContentY(qreal v) {
  if (qFuzzyCompare(m_contentY + 1.0, v + 1.0)) {
    return;
  }
  m_contentY = v;
  syncCursor();
  emit scrollChanged();
  update();
}

void NullaEditorView::setRightInset(qreal v) {
  if (qFuzzyCompare(m_rightInset + 1.0, v + 1.0)) {
    return;
  }
  m_rightInset = v;
  emit insetsChanged();
}

void NullaEditorView::setBottomInset(qreal v) {
  if (qFuzzyCompare(m_bottomInset + 1.0, v + 1.0)) {
    return;
  }
  m_bottomInset = v;
  emit insetsChanged();
}

void NullaEditorView::setTextColor(const QColor &c) {
  if (m_textColor == c) {
    return;
  }
  m_textColor = c;
  updateTokenColors();
  emit appearanceChanged();
  update();
}

void NullaEditorView::setGutterBackground(const QColor &c) {
  if (m_gutterBackground == c) {
    return;
  }
  m_gutterBackground = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setGutterBorder(const QColor &c) {
  if (m_gutterBorder == c) {
    return;
  }
  m_gutterBorder = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setGutterTextColor(const QColor &c) {
  if (m_gutterTextColor == c) {
    return;
  }
  m_gutterTextColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setGutterActiveTextColor(const QColor &c) {
  if (m_gutterActiveTextColor == c) {
    return;
  }
  m_gutterActiveTextColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setGutterActiveLineColor(const QColor &c) {
  if (m_gutterActiveLineColor == c) {
    return;
  }
  m_gutterActiveLineColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setSelectionColor(const QColor &c) {
  if (m_selectionColor == c) {
    return;
  }
  m_selectionColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setCaretColor(const QColor &c) {
  if (m_caretColor == c) {
    return;
  }
  m_caretColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setCaretSelectionColor(const QColor &c) {
  if (m_caretSelectionColor == c) {
    return;
  }
  m_caretSelectionColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setGuideColor(const QColor &c) {
  if (m_guideColor == c) {
    return;
  }
  m_guideColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::setActiveGuideColor(const QColor &c) {
  if (m_activeGuideColor == c) {
    return;
  }
  m_activeGuideColor = c;
  emit appearanceChanged();
  update();
}

void NullaEditorView::performAction(const QString &action) {
  if (!m_session) {
    return;
  }
  if (action == QLatin1String("undo")) {
    m_session->undo();
    emit edited();
    emit cursorMoved();
  } else if (action == QLatin1String("redo")) {
    m_session->redo();
    emit edited();
    emit cursorMoved();
  } else if (action == QLatin1String("cut")) {
    copyToClipboard(true);
  } else if (action == QLatin1String("copy")) {
    copyToClipboard(false);
  } else if (action == QLatin1String("paste")) {
    pasteFromClipboard(false);
  } else if (action == QLatin1String("delete")) {
    if (m_session->hasSelection()) {
      m_session->deleteForward(false);
      emit edited();
      emit cursorMoved();
    }
  } else if (action == QLatin1String("duplicate")) {
    m_session->duplicate();
    emit edited();
    emit cursorMoved();
  } else if (action == QLatin1String("comment")) {
    m_session->toggleComment();
    emit edited();
    emit cursorMoved();
  } else if (action == QLatin1String("formatSql")) {
    if (m_session->formatSqlKeywords()) {
      emit edited();
      emit cursorMoved();
    }
  } else if (action == QLatin1String("selectall")) {
    m_session->selectAll();
    pushPrimarySelection();
  } else if (action == QLatin1String("find")) {
    emit actionRequested(QStringLiteral("find"));
  }
  restartBlink();
}

bool NullaEditorView::clipboardHasText() const {
  if (const QClipboard *cb = QGuiApplication::clipboard()) {
    return !cb->text(QClipboard::Clipboard).isEmpty();
  }
  return false;
}

QPointF NullaEditorView::cursorViewportPos() const {
  return QPointF(m_cursorRect.x(), m_cursorRect.y() + m_cursorRect.height());
}

void NullaEditorView::updateMetrics() {
  m_font.setStyleStrategy(QFont::PreferDefault);
  m_fontDemi = m_font;
  m_fontDemi.setWeight(QFont::DemiBold);
  m_fontMedium = m_font;
  m_fontMedium.setWeight(QFont::Medium);
  m_fontItalic = m_font;
  m_fontItalic.setItalic(true);

  m_metrics = QFontMetricsF(m_font);
  m_charWidth = qMax(1.0, m_metrics.horizontalAdvance(QLatin1Char(' ')));
  m_lineHeight = qMax(1.0, std::ceil(m_metrics.height()));
  m_ascent = m_metrics.ascent();
  updatePreeditOffset();
}

void NullaEditorView::updateTokenColors() {
  m_tokColors[NULLA_TOK_PLAIN] = m_textColor;
  m_tokColors[NULLA_TOK_KEYWORD] =
      m_darkMode ? QColor(0xC7, 0x92, 0xEA) : QColor(0x7C, 0x3A, 0xED);
  m_tokColors[NULLA_TOK_TYPE] =
      m_darkMode ? QColor(0x7D, 0xCF, 0xFF) : QColor(0x02, 0x84, 0xC7);
  m_tokColors[NULLA_TOK_NUMBER] =
      m_darkMode ? QColor(0xFF, 0x9E, 0x64) : QColor(0xC2, 0x41, 0x0C);
  m_tokColors[NULLA_TOK_KEY] =
      m_darkMode ? QColor(0x7A, 0xA2, 0xF7) : QColor(0x25, 0x63, 0xEB);
  m_tokColors[NULLA_TOK_STRING] =
      m_darkMode ? QColor(0x9E, 0xCE, 0x6A) : QColor(0x15, 0x80, 0x3D);
  m_tokColors[NULLA_TOK_COMMENT] =
      m_darkMode ? QColor(0x63, 0x6A, 0x78) : QColor(0x85, 0x8C, 0x99);
}

void NullaEditorView::updateGutterWidth() {
  const int lines = m_session ? qMax(1, m_session->lineCount()) : 1;
  int v = lines;
  int digits = 0;
  while (v > 0) {
    v /= 10;
    ++digits;
  }
  digits = qMax(2, digits);
  if (digits == m_gutterDigits) {
    return;
  }
  m_gutterDigits = digits;
  const qreal w = std::ceil(
      m_metrics.horizontalAdvance(QString(digits, QLatin1Char('9'))) + 22.0);
  if (!qFuzzyCompare(m_gutterWidth, w)) {
    m_gutterWidth = w;
    emit metricsChanged();
  }
}

size_t NullaEditorView::rawWrapCols() const {
  if (!m_wordWrap || m_charWidth <= 0.0 || width() <= 0.0) {
    return 0;
  }
  const qreal avail = width() - gutterWidth() - kPadLeft - kPadLeft - 8.0;
  return std::max<size_t>(
      8, static_cast<size_t>(std::floor(qMax(0.0, avail) / m_charWidth)));
}

size_t NullaEditorView::effectiveWrapCols() const {
  if (!m_wordWrap) {
    return 0;
  }
  if (m_wrapResizeTimer.isActive() && m_cachedWrapCols > 0) {
    return m_cachedWrapCols;
  }
  return rawWrapCols();
}

void NullaEditorView::onWrapResizeTimeout() {
  if (!m_wordWrap) {
    return;
  }
  const size_t nextCols = rawWrapCols();
  if (nextCols != m_cachedWrapCols) {
    m_cachedWrapCols = nextCols;
    updateContentSize();
    syncCursor();
    update();
  }
}

void NullaEditorView::updateContentSize() {
  const size_t wrapCols = effectiveWrapCols();
  qreal nextH = 0.0;
  qreal nextW = 0.0;
  if (wrapCols > 0) {
    const size_t rows =
        (m_session && m_session->doc())
            ? qMax<size_t>(1, nulla_doc_total_vis_rows(m_session->doc(), wrapCols))
            : 1;
    nextH = static_cast<qreal>(rows) * m_lineHeight + kPadTop + kScrollPadBottom;
    nextW = 0.0;
  } else {
    const int lines = m_session ? qMax(1, m_session->lineCount()) : 1;
    const int cols = m_session ? qMax(0, m_session->maxLineColumns()) : 0;
    nextH =
        static_cast<qreal>(lines) * m_lineHeight + kPadTop + kScrollPadBottom;
    nextW =
        static_cast<qreal>(cols) * m_charWidth + kPadLeft + kScrollPadRight;
  }
  if (!qFuzzyCompare(m_docContentWidth + 1.0, nextW + 1.0) ||
      !qFuzzyCompare(m_docContentHeight + 1.0, nextH + 1.0)) {
    m_docContentWidth = nextW;
    m_docContentHeight = nextH;
    emit contentSizeChanged();
  }
}

void NullaEditorView::syncCursor() {
  const size_t wrapCols = effectiveWrapCols();
  size_t row = 0;
  size_t visCol = 0;
  size_t logicalLine = 0;
  bool hasSel = false;
  if (m_session) {
    m_session->cursorLineVisCol(row, visCol, wrapCols);
    logicalLine = static_cast<size_t>(qMax(0, m_session->cursorLine() - 1));
    hasSel = m_session->hasSelection();
  }
  m_cursorLine0 = logicalLine;
  m_cursorVisCol = visCol;

  const qreal effContentX = wrapCols > 0 ? 0.0 : m_contentX;
  const qreal x =
      kPadLeft + static_cast<qreal>(visCol) * m_charWidth - effContentX;
  const qreal y =
      kPadTop + static_cast<qreal>(row) * m_lineHeight - m_contentY;
  const QRectF nextRect(x, y, hasSel ? 2.5 : 2.0, m_lineHeight);
  if (m_cursorRect != nextRect || m_hasSelection != hasSel) {
    m_cursorRect = nextRect;
    m_hasSelection = hasSel;
    emit cursorRectChanged();
  }
  if (QGuiApplication::inputMethod()) {
    QGuiApplication::inputMethod()->update(Qt::ImCursorRectangle);
  }
}

NullaEditorView::HitPos NullaEditorView::hitAt(const QPointF &pos) const {
  HitPos out;
  if (!m_session || !m_session->doc()) {
    return out;
  }
  const size_t wrapCols = effectiveWrapCols();
  const size_t totalRows =
      wrapCols > 0 ? qMax<size_t>(1, nulla_doc_total_vis_rows(m_session->doc(), wrapCols))
                   : static_cast<size_t>(qMax(1, m_session->lineCount()));
  const qreal docY = pos.y() + m_contentY - kPadTop;
  const qint64 rawRow = static_cast<qint64>(std::floor(docY / m_lineHeight));
  out.line = static_cast<size_t>(
      qBound<qint64>(0, rawRow, static_cast<qint64>(totalRows - 1)));
  out.logicalLine =
      wrapCols > 0
          ? nulla_doc_vis_row_to_logical_line(m_session->doc(), out.line, wrapCols)
          : out.line;

  const qreal gw = gutterWidth();
  const qreal docX =
      (pos.x() - gw) + (wrapCols > 0 ? 0.0 : m_contentX) - kPadLeft;
  if (docX <= 0.0) {
    out.visCol = 0;
  } else {
    out.visCol =
        static_cast<size_t>(qMax<qint64>(0, qRound64(docX / m_charWidth)));
  }
  const size_t snappedByte = m_session->hitTest(out.line, out.visCol, wrapCols);
  out.byte = snappedByte;
  if (wrapCols == 0) {
    size_t exactLine = out.line;
    size_t exactCol = out.visCol;
    nulla_doc_byte_to_line_vis_col(m_session->doc(), snappedByte, &exactLine,
                                   &exactCol);
    out.visCol = exactCol;
  }
  return out;
}

void NullaEditorView::updatePreeditOffset() {
  const qreal next =
      m_preedit.isEmpty()
          ? 0.0
          : m_metrics.horizontalAdvance(m_preedit.left(m_preeditCursor));
  if (!qFuzzyCompare(m_preeditOffset + 1.0, next + 1.0)) {
    m_preeditOffset = next;
    emit caretChanged();
  }
}

void NullaEditorView::restartBlink() {
  if (!m_caretOn) {
    m_caretOn = true;
    emit caretChanged();
  }
  if (hasActiveFocus() && isVisible()) {
    m_blinkTimer.start();
  }
}

void NullaEditorView::onBlink() {
  if (!hasActiveFocus() || !isVisible()) {
    m_blinkTimer.stop();
    if (m_caretOn) {
      m_caretOn = false;
      emit caretChanged();
    }
    return;
  }
  m_caretOn = !m_caretOn;
  emit caretChanged();
}

void NullaEditorView::onContentChanged() {
  updateGutterWidth();
  if (m_wordWrap && !m_wrapResizeTimer.isActive()) {
    m_cachedWrapCols = rawWrapCols();
  }
  updateContentSize();
  syncCursor();
  update();
}

void NullaEditorView::onSelectionChanged() {
  syncCursor();
  update();
}

void NullaEditorView::onMaxColumnsChanged() {
  if (!m_wordWrap) {
    updateContentSize();
  }
}

void NullaEditorView::onAutoScroll() {
  if (!m_dragging || !m_session ||
      !QGuiApplication::mouseButtons().testFlag(Qt::LeftButton)) {
    m_dragging = false;
    m_autoScrollTimer.stop();
    return;
  }
  const qreal gw = gutterWidth();
  const qreal viewW = qMax(1.0, width() - gw - m_rightInset);
  const qreal viewH = qMax(1.0, height() - m_bottomInset);
  qreal dx = 0.0;
  qreal dy = 0.0;

  const qreal localX = m_lastMousePos.x() - gw;
  if (localX < 8.0) {
    dx = -qMax(12.0, (8.0 - localX) * 0.6);
  } else if (localX > viewW - 8.0) {
    dx = qMax(12.0, (localX - (viewW - 8.0)) * 0.6);
  }

  if (m_lastMousePos.y() < 8.0) {
    dy = -qMax(m_lineHeight, (8.0 - m_lastMousePos.y()) * 0.6);
  } else if (m_lastMousePos.y() > viewH - 8.0) {
    dy = qMax(m_lineHeight, (m_lastMousePos.y() - (viewH - 8.0)) * 0.6);
  }

  if (dx != 0.0 || dy != 0.0) {
    emit scrollByRequested(dx, dy);
  }
  const HitPos h = hitAt(m_lastMousePos);
  m_session->setSelectionBytes(m_dragAnchor, h.byte);
}

int NullaEditorView::pageLines() const {
  return qMax(
      1, static_cast<int>(std::floor(
             qMax(1.0, height() - m_bottomInset - kPadTop) / m_lineHeight)));
}

void NullaEditorView::copyToClipboard(bool cut) {
  if (!m_session) {
    return;
  }
  const QString txt =
      cut ? m_session->cutSelectionOrLine() : m_session->copySelectionOrLine();
  if (QClipboard *cb = QGuiApplication::clipboard()) {
    cb->setText(txt, QClipboard::Clipboard);
  }
  if (cut) {
    emit edited();
    emit cursorMoved();
  }
}

void NullaEditorView::pasteFromClipboard(bool selectionMode) {
  if (!m_session) {
    return;
  }
  const QClipboard *cb = QGuiApplication::clipboard();
  if (!cb) {
    return;
  }
  const QClipboard::Mode mode = (selectionMode && cb->supportsSelection())
                                    ? QClipboard::Selection
                                    : QClipboard::Clipboard;
  const QString txt = cb->text(mode);
  if (txt.isEmpty()) {
    return;
  }
  m_session->insertText(txt);
  emit edited();
  emit cursorMoved();
}

void NullaEditorView::pushPrimarySelection() {
  if (!m_session || !m_session->hasSelection()) {
    return;
  }
  if (QClipboard *cb = QGuiApplication::clipboard();
      cb && cb->supportsSelection()) {
    const size_t s = qMin(m_session->cursorByte(), m_session->anchorByte());
    const size_t e = qMax(m_session->cursorByte(), m_session->anchorByte());
    if (e - s <= 1024 * 1024) {
      cb->setText(m_session->selectedText(), QClipboard::Selection);
    }
  }
}

bool NullaEditorView::wantsShortcut(const QKeyEvent *e) const {
  const Qt::KeyboardModifiers m = e->modifiers();
  const bool ctrl = m.testFlag(Qt::ControlModifier);
  const bool alt = m.testFlag(Qt::AltModifier);
  const bool meta = m.testFlag(Qt::MetaModifier);
  const bool shift = m.testFlag(Qt::ShiftModifier);
  const int k = e->key();

  if (!ctrl && !alt && !meta &&
      (k == Qt::Key_Tab || k == Qt::Key_Backtab || k == Qt::Key_Menu)) {
    return true;
  }
  if (alt && !ctrl && !meta &&
      (k == Qt::Key_Up || k == Qt::Key_Down ||
       (!shift && (k == 0x0426 || k == 0x0446 || k == Qt::Key_F ||
                   k == 0x0410 || k == 0x0430)))) {
    return true;
  }
  if (ctrl && !alt && !meta) {
    if (isRussianShortcutKey(k) || k == Qt::Key_D || k == Qt::Key_L ||
        k == Qt::Key_Slash || k == Qt::Key_Question || k == Qt::Key_Return ||
        k == Qt::Key_Enter || k == Qt::Key_X || k == Qt::Key_C ||
        k == Qt::Key_V || k == Qt::Key_A || k == Qt::Key_Z || k == Qt::Key_Y ||
        (shift && k == Qt::Key_K) || k == Qt::Key_Left || k == Qt::Key_Right ||
        k == Qt::Key_Home || k == Qt::Key_End || k == Qt::Key_Backspace ||
        k == Qt::Key_Delete) {
      return true;
    }
  }
  return false;
}

bool NullaEditorView::event(QEvent *e) {
  if (e->type() == QEvent::ShortcutOverride) {
    auto *ke = static_cast<QKeyEvent *>(e);
    if (wantsShortcut(ke)) {
      ke->accept();
      return true;
    }
  } else if (e->type() == QEvent::KeyPress) {
    auto *ke = static_cast<QKeyEvent *>(e);
    if (ke->key() == Qt::Key_Tab || ke->key() == Qt::Key_Backtab) {
      keyPressEvent(ke);
      if (ke->isAccepted()) {
        return true;
      }
    }
  }
  return QQuickPaintedItem::event(e);
}

bool NullaEditorView::handleKey(QKeyEvent *e) {
  if (!m_session) {
    return false;
  }

  const int k = e->key();
  const Qt::KeyboardModifiers m = e->modifiers();
  const bool ctrl = m.testFlag(Qt::ControlModifier);
  const bool shift = m.testFlag(Qt::ShiftModifier);
  const bool alt = m.testFlag(Qt::AltModifier);
  const bool meta = m.testFlag(Qt::MetaModifier);

  if (k == Qt::Key_Menu && !ctrl && !alt && !meta) {
    emit contextMenuRequested(gutterWidth() + m_cursorRect.x(),
                              m_cursorRect.y() + m_cursorRect.height());
    return true;
  }
  if (k == Qt::Key_Tab && !ctrl && !alt && !shift) {
    m_session->indent(false);
    emit edited();
    emit cursorMoved();
    return true;
  }
  if ((k == Qt::Key_Backtab || (k == Qt::Key_Tab && shift)) && !ctrl && !alt) {
    m_session->indent(true);
    emit edited();
    emit cursorMoved();
    return true;
  }
  if (alt && !ctrl && !meta) {
    if (k == Qt::Key_Up) {
      if (m_session->moveLines(true)) {
        emit edited();
        emit cursorMoved();
      }
      return true;
    }
    if (k == Qt::Key_Down) {
      if (m_session->moveLines(false)) {
        emit edited();
        emit cursorMoved();
      }
      return true;
    }
    if (!shift && (k == 0x0426 || k == 0x0446)) {
      emit actionRequested(QStringLiteral("toggleWordWrap"));
      return true;
    }
    if (!shift && (k == Qt::Key_F || k == 0x0410 || k == 0x0430)) {
      if (m_session->formatSqlKeywords()) {
        emit edited();
        emit cursorMoved();
      }
      return true;
    }
  }

  if (ctrl && !alt && !meta) {
    if (k == Qt::Key_Return || k == Qt::Key_Enter) {
      m_session->insertLineSibling(shift);
      emit edited();
      emit cursorMoved();
      return true;
    }
    if ((k == Qt::Key_Z && shift) || k == Qt::Key_Y || k == 0x041D ||
        k == 0x043D) {
      m_session->redo();
      emit edited();
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_Z || k == 0x042F || k == 0x044F) {
      if (shift) {
        m_session->redo();
      } else {
        m_session->undo();
      }
      emit edited();
      emit cursorMoved();
      return true;
    }
    if ((k == Qt::Key_X || k == 0x0427 || k == 0x0447) && !shift) {
      copyToClipboard(true);
      return true;
    }
    if ((k == Qt::Key_C || k == 0x0421 || k == 0x0441) && !shift) {
      copyToClipboard(false);
      return true;
    }
    if ((k == Qt::Key_V || k == 0x041C || k == 0x043C) && !shift) {
      pasteFromClipboard(false);
      return true;
    }
    if ((k == Qt::Key_A || k == 0x0424 || k == 0x0444) && !shift) {
      m_session->selectAll();
      pushPrimarySelection();
      return true;
    }
    if (k == Qt::Key_D || k == 0x0412 || k == 0x0432) {
      m_session->duplicate();
      emit edited();
      emit cursorMoved();
      return true;
    }
    if (shift && (k == Qt::Key_K || k == 0x041B || k == 0x043B)) {
      m_session->deleteLines();
      emit edited();
      emit cursorMoved();
      return true;
    }
    if ((k == Qt::Key_L || k == 0x0414 || k == 0x0434) && !shift) {
      m_session->selectCurrentLine();
      pushPrimarySelection();
      return true;
    }
    if (k == Qt::Key_Slash || k == Qt::Key_Question) {
      m_session->toggleComment();
      emit edited();
      emit cursorMoved();
      return true;
    }
    if (k == 0x0410 || k == 0x0430) {
      emit actionRequested(QStringLiteral("find"));
      return true;
    }
    if (k == 0x0420 || k == 0x0440) {
      emit actionRequested(QStringLiteral("replace"));
      return true;
    }
    if (k == 0x041F || k == 0x043F) {
      emit actionRequested(QStringLiteral("goto"));
      return true;
    }
    if (k == 0x042B || k == 0x044B) {
      emit actionRequested(shift ? QStringLiteral("saveAs")
                                 : QStringLiteral("save"));
      return true;
    }
    if (k == 0x0429 || k == 0x0449) {
      emit actionRequested(QStringLiteral("open"));
      return true;
    }
    if (k == 0x0415 || k == 0x0435 || k == 0x0422 || k == 0x0442) {
      emit actionRequested(QStringLiteral("newTab"));
      return true;
    }
    if (k == 0x0426 || k == 0x0446) {
      emit actionRequested(QStringLiteral("closeTab"));
      return true;
    }
    if (k == 0x0419 || k == 0x0439) {
      emit actionRequested(QStringLiteral("quit"));
      return true;
    }
    if (k == 0x0411 || k == 0x0431) {
      emit actionRequested(QStringLiteral("settings"));
      return true;
    }
  }

  if (!alt && !meta) {
    const size_t wrapCols = effectiveWrapCols();
    if (k == Qt::Key_Left) {
      m_session->moveCursor(ctrl ? NULLA_MOVE_WORD_LEFT : NULLA_MOVE_LEFT,
                            shift, pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_Right) {
      m_session->moveCursor(ctrl ? NULLA_MOVE_WORD_RIGHT : NULLA_MOVE_RIGHT,
                            shift, pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_Up && !ctrl) {
      m_session->moveCursor(NULLA_MOVE_UP, shift, pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_Down && !ctrl) {
      m_session->moveCursor(NULLA_MOVE_DOWN, shift, pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_Home) {
      m_session->moveCursor(ctrl ? NULLA_MOVE_DOC_START : NULLA_MOVE_HOME,
                            shift, pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_End) {
      m_session->moveCursor(ctrl ? NULLA_MOVE_DOC_END : NULLA_MOVE_END, shift,
                            pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_PageUp && !ctrl) {
      m_session->moveCursor(NULLA_MOVE_PAGE_UP, shift, pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_PageDown && !ctrl) {
      m_session->moveCursor(NULLA_MOVE_PAGE_DOWN, shift, pageLines(), wrapCols);
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_Backspace) {
      m_session->backspace(ctrl);
      emit edited();
      emit cursorMoved();
      return true;
    }
    if (k == Qt::Key_Delete) {
      m_session->deleteForward(ctrl);
      emit edited();
      emit cursorMoved();
      return true;
    }
    if ((k == Qt::Key_Return || k == Qt::Key_Enter) && !ctrl) {
      m_session->insertNewline();
      emit edited();
      emit cursorMoved();
      return true;
    }
  }

  const bool altGr = ctrl && alt && !meta;
  if ((!ctrl && !meta && (!alt || !e->text().isEmpty())) ||
      (altGr && !e->text().isEmpty())) {
    const QString txt = e->text();
    if (!txt.isEmpty()) {
      const QChar first = txt.at(0);
      if (first.unicode() >= 0x20 && first.unicode() != 0x7F) {
        m_session->typeText(txt);
        emit edited();
        emit cursorMoved();
        return true;
      }
    }
  }

  return false;
}

void NullaEditorView::keyPressEvent(QKeyEvent *e) {
  if (handleKey(e)) {
    restartBlink();
    e->accept();
  } else {
    e->ignore();
  }
}

void NullaEditorView::inputMethodEvent(QInputMethodEvent *e) {
  if (!m_session) {
    e->ignore();
    return;
  }
  const int repStart = e->replacementStart();
  const int repLen = e->replacementLength();
  const QString commit = e->commitString();
  if (repLen == 0 && repStart == 0 && commit.size() == 1) {
    m_session->typeText(commit);
    emit edited();
    emit cursorMoved();
  } else if (repLen > 0 || !commit.isEmpty()) {
    m_session->replaceUtf16Range(repStart, repLen, commit);
    emit edited();
    emit cursorMoved();
  }
  m_preedit = e->preeditString();
  m_preeditCursor = m_preedit.size();
  for (const auto &attr : e->attributes()) {
    if (attr.type == QInputMethodEvent::Cursor) {
      m_preeditCursor = qBound(0, attr.start, m_preedit.size());
    }
  }
  updatePreeditOffset();
  restartBlink();
  update();
  e->accept();
}

QVariant NullaEditorView::inputMethodQuery(Qt::InputMethodQuery query) const {
  switch (query) {
  case Qt::ImEnabled:
    return true;
  case Qt::ImCursorRectangle:
    return QRectF(gutterWidth() + m_cursorRect.x(), m_cursorRect.y(), 2.0,
                  m_lineHeight);
  case Qt::ImFont:
    return m_font;
  default:
    return QQuickPaintedItem::inputMethodQuery(query);
  }
}

void NullaEditorView::mousePressEvent(QMouseEvent *e) {
  forceActiveFocus();
  if (!m_preedit.isEmpty()) {
    m_preedit.clear();
    m_preeditCursor = 0;
    updatePreeditOffset();
    update();
  }
  if (!m_session) {
    return;
  }
  const QPointF p = e->position();

  if (e->button() == Qt::RightButton) {
    const HitPos h = hitAt(p);
    const size_t s = qMin(m_session->cursorByte(), m_session->anchorByte());
    const size_t end = qMax(m_session->cursorByte(), m_session->anchorByte());
    if (!m_session->hasSelection() || h.byte < s || h.byte > end) {
      m_session->setSelectionBytes(h.byte, h.byte);
    }
    emit contextMenuRequested(p.x(), p.y());
    e->accept();
    return;
  }

  if (e->button() == Qt::MiddleButton) {
    const HitPos h = hitAt(p);
    m_session->setSelectionBytes(h.byte, h.byte);
    pasteFromClipboard(true);
    restartBlink();
    e->accept();
    return;
  }

  if (e->button() == Qt::LeftButton) {
    const HitPos h = hitAt(p);
    if (m_lastDoubleClick.isValid() && m_lastDoubleClick.elapsed() <= 450 &&
        (p - m_lastDoubleClickPos).manhattanLength() < 8.0) {
      m_session->selectLineAt(h.logicalLine);
      m_dragging = false;
      m_lastDoubleClick.invalidate();
      pushPrimarySelection();
      restartBlink();
      e->accept();
      return;
    }

    if (p.x() < gutterWidth()) {
      m_session->selectLineAt(h.logicalLine);
      m_dragAnchor = m_session->anchorByte();
      m_dragging = true;
    } else if (e->modifiers().testFlag(Qt::ShiftModifier)) {
      m_dragAnchor = m_session->anchorByte();
      m_session->setSelectionBytes(m_dragAnchor, h.byte);
      m_dragging = true;
    } else {
      m_dragAnchor = h.byte;
      m_session->setSelectionBytes(h.byte, h.byte);
      m_dragging = true;
    }
    m_lastMousePos = p;
    restartBlink();
    e->accept();
  }
}

void NullaEditorView::mouseMoveEvent(QMouseEvent *e) {
  if (!m_dragging || !m_session) {
    return;
  }
  if (!e->buttons().testFlag(Qt::LeftButton)) {
    m_dragging = false;
    m_autoScrollTimer.stop();
    return;
  }
  const QPointF p = e->position();
  m_lastMousePos = p;
  const HitPos h = hitAt(p);
  m_session->setSelectionBytes(m_dragAnchor, h.byte);

  const qreal gw = gutterWidth();
  const qreal viewW = width() - gw - m_rightInset;
  const qreal viewH = height() - m_bottomInset;
  const bool outside = (p.x() - gw) < 8.0 || (p.x() - gw) > viewW - 8.0 ||
                       p.y() < 8.0 || p.y() > viewH - 8.0;
  if (outside) {
    if (!m_autoScrollTimer.isActive()) {
      m_autoScrollTimer.start();
    }
  } else {
    m_autoScrollTimer.stop();
  }
  e->accept();
}

void NullaEditorView::mouseReleaseEvent(QMouseEvent *e) {
  if (e->button() == Qt::LeftButton && m_dragging) {
    m_dragging = false;
    m_autoScrollTimer.stop();
    pushPrimarySelection();
    e->accept();
  }
}

void NullaEditorView::mouseDoubleClickEvent(QMouseEvent *e) {
  if (e->button() == Qt::LeftButton && m_session &&
      e->position().x() >= gutterWidth()) {
    const HitPos h = hitAt(e->position());
    m_session->selectWordAt(h.line, h.visCol, effectiveWrapCols());
    m_dragging = false;
    m_lastDoubleClick.start();
    m_lastDoubleClickPos = e->position();
    pushPrimarySelection();
    restartBlink();
    e->accept();
  }
}

void NullaEditorView::mouseUngrabEvent() {
  QQuickPaintedItem::mouseUngrabEvent();
  m_dragging = false;
  m_autoScrollTimer.stop();
}

void NullaEditorView::focusInEvent(QFocusEvent *e) {
  QQuickPaintedItem::focusInEvent(e);
  restartBlink();
  update();
}

void NullaEditorView::focusOutEvent(QFocusEvent *e) {
  QQuickPaintedItem::focusOutEvent(e);
  m_blinkTimer.stop();
  if (m_caretOn) {
    m_caretOn = false;
    emit caretChanged();
  }
  m_preedit.clear();
  m_preeditCursor = 0;
  updatePreeditOffset();
  update();
}

void NullaEditorView::geometryChange(const QRectF &newGeometry,
                                     const QRectF &oldGeometry) {
  QQuickPaintedItem::geometryChange(newGeometry, oldGeometry);
  if (newGeometry.size() != oldGeometry.size()) {
    if (m_wordWrap && !qFuzzyCompare(newGeometry.width() + 1.0,
                                     oldGeometry.width() + 1.0)) {
      const size_t nextCols = rawWrapCols();
      if (nextCols != m_cachedWrapCols) {
        // Coalesce rapid rewraps on large documents while keeping small files instant.
        if (m_session && m_session->lineCount() > 10000 &&
            m_cachedWrapCols > 0) {
          if (!m_wrapResizeTimer.isActive()) {
            m_wrapResizeTimer.start();
          }
        } else {
          m_wrapResizeTimer.stop();
          m_cachedWrapCols = nextCols;
          updateContentSize();
          syncCursor();
        }
      }
    }
    update();
  }
}

void NullaEditorView::applyTokenStyle(QPainter *p, uint8_t kind,
                                      const QColor *overrideColor) {
  if (overrideColor) {
    if (!m_lastStyleOverride || m_lastStyleKind != static_cast<int>(kind)) {
      p->setFont(m_font);
      p->setPen(*overrideColor);
      m_lastStyleOverride = true;
      m_lastStyleKind = static_cast<int>(kind);
    }
    return;
  }
  if (!m_lastStyleOverride && m_lastStyleKind == static_cast<int>(kind)) {
    return;
  }
  m_lastStyleOverride = false;
  m_lastStyleKind = static_cast<int>(kind);

  switch (kind) {
  case NULLA_TOK_KEYWORD:
    p->setFont(m_fontDemi);
    p->setPen(m_tokColors[NULLA_TOK_KEYWORD]);
    break;
  case NULLA_TOK_TYPE:
    p->setFont(m_fontMedium);
    p->setPen(m_tokColors[NULLA_TOK_TYPE]);
    break;
  case NULLA_TOK_NUMBER:
    p->setFont(m_font);
    p->setPen(m_tokColors[NULLA_TOK_NUMBER]);
    break;
  case NULLA_TOK_KEY:
    p->setFont(m_fontMedium);
    p->setPen(m_tokColors[NULLA_TOK_KEY]);
    break;
  case NULLA_TOK_STRING:
    p->setFont(m_font);
    p->setPen(m_tokColors[NULLA_TOK_STRING]);
    break;
  case NULLA_TOK_COMMENT:
    p->setFont(m_fontItalic);
    p->setPen(m_tokColors[NULLA_TOK_COMMENT]);
    break;
  default:
    p->setFont(m_font);
    p->setPen(m_tokColors[NULLA_TOK_PLAIN]);
    break;
  }
}

size_t NullaEditorView::drawRun(QPainter *p, const uint8_t *text, size_t from,
                                size_t to, size_t startCol, qreal xBase,
                                qreal baseline) {
  size_t col = startCol;
  size_t i = from;
  m_drawScratch.resize(0);
  size_t segCol = col;

  auto flushScratch = [&]() {
    if (!m_drawScratch.isEmpty()) {
      p->drawText(
          QPointF(xBase + static_cast<qreal>(segCol) * m_charWidth, baseline),
          m_drawScratch);
      m_drawScratch.resize(0);
    }
  };

  while (i < to) {
    const unsigned char b = text[i];
    if (b == '\t') {
      flushScratch();
      col += 4 - (col % 4);
      segCol = col;
      i += 1;
      continue;
    }
    if (b < 0x80) {
      if (b >= 0x20 && b != 0x7F) {
        m_drawScratch.append(QChar(static_cast<char16_t>(b)));
        col += 1;
      }
      i += 1;
      continue;
    }

    uint32_t cp = 0xFFFD;
    size_t step = 1;
    if ((b & 0xE0) == 0xC0 && i + 1 < to && (text[i + 1] & 0xC0) == 0x80) {
      cp = (static_cast<uint32_t>(b & 0x1F) << 6) |
           static_cast<uint32_t>(text[i + 1] & 0x3F);
      step = 2;
    } else if ((b & 0xF0) == 0xE0 && i + 2 < to &&
               (text[i + 1] & 0xC0) == 0x80 && (text[i + 2] & 0xC0) == 0x80) {
      cp = (static_cast<uint32_t>(b & 0x0F) << 12) |
           (static_cast<uint32_t>(text[i + 1] & 0x3F) << 6) |
           static_cast<uint32_t>(text[i + 2] & 0x3F);
      step = 3;
    } else if ((b & 0xF8) == 0xF0 && i + 3 < to &&
               (text[i + 1] & 0xC0) == 0x80 && (text[i + 2] & 0xC0) == 0x80 &&
               (text[i + 3] & 0xC0) == 0x80) {
      cp = (static_cast<uint32_t>(b & 0x07) << 18) |
           (static_cast<uint32_t>(text[i + 1] & 0x3F) << 12) |
           (static_cast<uint32_t>(text[i + 2] & 0x3F) << 6) |
           static_cast<uint32_t>(text[i + 3] & 0x3F);
      step = 4;
    }

    const bool zeroW = isZeroWidthCodePoint(cp);
    const bool wide = !zeroW && isWideCodePoint(cp);
    if (wide) {
      flushScratch();
      segCol = col;
    }

    if (cp <= 0xFFFF) {
      m_drawScratch.append(QChar(static_cast<char16_t>(cp)));
    } else if (cp <= 0x10FFFF) {
      const uint32_t u = cp - 0x10000;
      m_drawScratch.append(QChar(static_cast<char16_t>(0xD800 + (u >> 10))));
      m_drawScratch.append(QChar(static_cast<char16_t>(0xDC00 + (u & 0x3FF))));
    } else {
      m_drawScratch.append(QChar(static_cast<char16_t>(0xFFFD)));
    }

    if (wide) {
      flushScratch();
      col += 2;
      segCol = col;
    } else if (!zeroW) {
      col += 1;
    }
    i += step;
  }

  flushScratch();
  return col;
}

void NullaEditorView::drawLineText(QPainter *p,
                                   const NullaViewportSnapshot &snap,
                                   const NullaVisLine &ln, qreal xBase,
                                   qreal baseline,
                                   const QColor *overrideColor) {
  if (ln.text_len == 0 || !snap.utf8_data) {
    return;
  }
  const uint8_t *lineData = snap.utf8_data + ln.text_offset;
  if (ln.token_count == 0 || !snap.tokens) {
    applyTokenStyle(p, NULLA_TOK_PLAIN, overrideColor);
    drawRun(p, lineData, 0, ln.text_len, ln.start_vis_col, xBase, baseline);
    return;
  }

  size_t col = ln.start_vis_col;
  for (uint32_t ti = 0; ti < ln.token_count; ++ti) {
    const NullaVisToken &tok = snap.tokens[ln.token_offset + ti];
    const size_t from = std::min<size_t>(tok.rel_start, ln.text_len);
    const size_t to = std::min<size_t>(from + tok.rel_len, ln.text_len);
    if (to <= from) {
      continue;
    }
    applyTokenStyle(p, tok.kind, overrideColor);
    col = drawRun(p, lineData, from, to, col, xBase, baseline);
  }
}

void NullaEditorView::paint(QPainter *painter) {
  if (!m_session || !m_session->doc() || width() <= 0.0 || height() <= 0.0) {
    return;
  }

  const qreal gw = qMin(gutterWidth(), width());
  const qreal textViewW = qMax(0.0, width() - gw);
  const qreal docTop = qMax(0.0, m_contentY - kPadTop);
  const size_t wrapCols = effectiveWrapCols();
  const size_t totalRows =
      wrapCols > 0
          ? qMax<size_t>(1, nulla_doc_total_vis_rows(m_session->doc(), wrapCols))
          : static_cast<size_t>(qMax(1, m_session->lineCount()));
  const size_t firstRow = std::min<size_t>(
      static_cast<size_t>(std::floor(docTop / m_lineHeight)), totalRows - 1);
  const size_t visLines =
      static_cast<size_t>(std::ceil((height() + kPadTop) / m_lineHeight)) + 2;

  const qreal docLeft =
      wrapCols > 0 ? 0.0 : qMax(0.0, m_contentX - kPadLeft);
  const size_t firstVisCol =
      wrapCols > 0 ? 0 : static_cast<size_t>(std::floor(docLeft / m_charWidth));
  const size_t maxVisCols =
      wrapCols > 0
          ? wrapCols
          : (static_cast<size_t>(std::ceil((textViewW + kPadLeft) / m_charWidth)) +
             4);

  NullaViewportSnapshot snap{};
  if (!nulla_doc_build_viewport(m_session->doc(), firstRow, visLines,
                                firstVisCol, maxVisCols, wrapCols,
                                m_showIndentGuides, &snap)) {
    return;
  }

  if (wrapCols == 0) {
    size_t maxSeenCols = 0;
    for (size_t i = 0; i < snap.line_count; ++i) {
      maxSeenCols = std::max(maxSeenCols, snap.lines[i].line_total_vis_cols);
    }
    const int seenCols =
        static_cast<int>(std::min<size_t>(maxSeenCols, 50000000));
    if (seenCols > m_session->maxLineColumns()) {
      QPointer<TabSession> sessionPtr = m_session;
      QMetaObject::invokeMethod(
          m_session,
          [sessionPtr, seenCols]() {
            if (sessionPtr) {
              sessionPtr->noteLineColumns(seenCols);
            }
          },
          Qt::QueuedConnection);
    }
  }

  const bool focused = hasActiveFocus();

  if (m_showLineNumbers && gw > 0.0) {
    painter->save();
    painter->setClipRect(QRectF(0.0, 0.0, gw, height()));
    if (gw > 1.0) {
      painter->fillRect(QRectF(0.0, 0.0, gw - 1.0, height()),
                        m_gutterBackground);
    }
    painter->setRenderHint(QPainter::TextAntialiasing, true);
    painter->setFont(m_font);

    for (size_t i = 0; i < snap.line_count; ++i) {
      const NullaVisLine &ln = snap.lines[i];
      const qreal y =
          kPadTop + static_cast<qreal>(firstRow + i) * m_lineHeight - m_contentY;
      if (y + m_lineHeight < 0.0 || y > height()) {
        continue;
      }
      const bool isCur = (ln.line_idx == m_cursorLine0);
      if (isCur && focused && m_gutterActiveLineColor.alpha() > 0) {
        painter->fillRect(QRectF(0.0, y, gw - 1.0, m_lineHeight),
                          m_gutterActiveLineColor);
      }
      if (ln.is_wrap_cont != 0) {
        continue;
      }
      painter->setPen(isCur ? m_gutterActiveTextColor : m_gutterTextColor);
      size_t num = ln.line_idx + 1;
      char numBuf[24];
      int nLen = 0;
      do {
        numBuf[nLen++] = static_cast<char>('0' + (num % 10));
        num /= 10;
      } while (num > 0 && nLen < 24);
      m_drawScratch.resize(nLen);
      QChar *ndst = m_drawScratch.data();
      for (int k = 0; k < nLen; ++k) {
        ndst[k] = QChar(static_cast<char16_t>(numBuf[nLen - 1 - k]));
      }
      painter->drawText(QRectF(0.0, y, gw - 1.0, m_lineHeight),
                        Qt::AlignHCenter | Qt::AlignVCenter, m_drawScratch);
    }

    painter->fillRect(QRectF(gw - 1.0, 0.0, 1.0, height()), m_gutterBorder);
    painter->restore();
  }

  if (textViewW <= 0.0) {
    return;
  }

  painter->save();
  painter->setClipRect(QRectF(gw, 0.0, textViewW, height()));

  const qreal xOrigin = gw + kPadLeft - (wrapCols > 0 ? 0.0 : m_contentX);
  auto rowXBase = [&](const NullaVisLine &ln) -> qreal {
    if (wrapCols > 0) {
      return gw + kPadLeft - static_cast<qreal>(ln.start_vis_col) * m_charWidth;
    }
    return xOrigin;
  };

  if (!m_searchQueryUtf8.isEmpty()) {
    const NullaVisMatch *matchesPtr = nullptr;
    size_t matchCount = 0;
    nulla_doc_collect_viewport_matches(
        m_session->doc(),
        reinterpret_cast<const uint8_t *>(m_searchQueryUtf8.constData()),
        static_cast<size_t>(m_searchQueryUtf8.size()), m_searchCaseSensitive,
        &matchesPtr, &matchCount);
    if (matchesPtr && matchCount > 0) {
      painter->setRenderHint(QPainter::Antialiasing, false);
      QColor activeBorder = m_searchMatchActiveColor;
      activeBorder.setAlpha(220);
      for (size_t mi = 0; mi < matchCount; ++mi) {
        const NullaVisMatch &m = matchesPtr[mi];
        if (m.vis_row_idx >= snap.line_count) {
          continue;
        }
        const NullaVisLine &ln = snap.lines[m.vis_row_idx];
        const qreal y = kPadTop +
                        static_cast<qreal>(firstRow + m.vis_row_idx) * m_lineHeight -
                        m_contentY;
        if (y + m_lineHeight < 0.0 || y > height()) {
          continue;
        }
        const qreal mx =
            rowXBase(ln) + static_cast<qreal>(m.start_vis_col) * m_charWidth;
        const qreal mw =
            static_cast<qreal>(m.end_vis_col - m.start_vis_col) * m_charWidth;
        const QRectF r(mx, y, mw, m_lineHeight);
        painter->fillRect(r, m.is_active ? m_searchMatchActiveColor : m_searchMatchColor);
        if (m.is_active) {
          painter->setPen(QPen(activeBorder, 1.0));
          painter->setBrush(Qt::NoBrush);
          painter->drawRect(r.adjusted(0.5, 0.5, -0.5, -0.5));
        }
      }
    }
  }

  for (size_t i = 0; i < snap.line_count; ++i) {
    const NullaVisLine &ln = snap.lines[i];
    if (!ln.has_selection) {
      continue;
    }
    const qreal y =
        kPadTop + static_cast<qreal>(firstRow + i) * m_lineHeight - m_contentY;
    if (y + m_lineHeight < 0.0 || y > height()) {
      continue;
    }
    const uint8_t *lineData =
        snap.utf8_data ? (snap.utf8_data + ln.text_offset) : nullptr;
    size_t selColStart = ln.start_vis_col;
    size_t selColEnd = ln.start_vis_col;
    if (ln.sel_before_slice) {
      selColStart = wrapCols > 0 ? ln.start_vis_col : firstVisCol;
    } else if (lineData) {
      selColStart = utf8PrefixVisCol(lineData, ln.text_len, ln.sel_rel_start,
                                     ln.start_vis_col);
    }
    if (ln.eol_selected) {
      selColEnd =
          wrapCols > 0
              ? (ln.start_vis_col + maxVisCols + 2)
              : std::max(ln.line_total_vis_cols + 1, firstVisCol + maxVisCols + 2);
    } else if (lineData && ln.sel_rel_end > ln.sel_rel_start) {
      selColEnd = utf8PrefixVisCol(lineData, ln.text_len, ln.sel_rel_end,
                                   ln.start_vis_col);
    }
    if (selColEnd > selColStart) {
      const qreal sx =
          rowXBase(ln) + static_cast<qreal>(selColStart) * m_charWidth;
      const qreal sw =
          static_cast<qreal>(selColEnd - selColStart) * m_charWidth;
      painter->fillRect(QRectF(sx, y, sw, m_lineHeight), m_selectionColor);
    }
  }

  if (focused) {
    NullaVisBracket brackets[2]{};
    const size_t bCount =
        nulla_doc_viewport_matching_brackets(m_session->doc(), brackets, 2);
    if (bCount > 0) {
      painter->setRenderHint(QPainter::Antialiasing, false);
      QColor bBorder = m_caretSelectionColor;
      bBorder.setAlpha(190);
      painter->setPen(QPen(bBorder, 1.0));
      painter->setBrush(Qt::NoBrush);
      for (size_t bi = 0; bi < bCount; ++bi) {
        const NullaVisBracket &b = brackets[bi];
        if (b.vis_row_idx >= snap.line_count) {
          continue;
        }
        const NullaVisLine &ln = snap.lines[b.vis_row_idx];
        const qreal y = kPadTop +
                        static_cast<qreal>(firstRow + b.vis_row_idx) * m_lineHeight -
                        m_contentY;
        if (y + m_lineHeight < 0.0 || y > height()) {
          continue;
        }
        const qreal bx =
            rowXBase(ln) + static_cast<qreal>(b.vis_col) * m_charWidth;
        const QRectF br(bx, y, m_charWidth, m_lineHeight);
        painter->fillRect(br, m_bracketMatchColor);
        painter->drawRect(br.adjusted(0.5, 0.5, -0.5, -0.5));
      }
    }
  }

  if (m_showIndentGuides && snap.guide_count > 0 && snap.guides) {
    painter->setRenderHint(QPainter::Antialiasing, false);
    for (size_t i = 0; i < snap.line_count; ++i) {
      const NullaVisLine &ln = snap.lines[i];
      if (ln.guide_count == 0) {
        continue;
      }
      const qreal y0 =
          std::round(kPadTop + static_cast<qreal>(firstRow + i) * m_lineHeight -
                     m_contentY);
      const qreal y1 = std::round(
          kPadTop + static_cast<qreal>(firstRow + i + 1) * m_lineHeight -
          m_contentY);
      if (y1 <= 0.0 || y0 >= height()) {
        continue;
      }
      const qreal gh = qMax(1.0, y1 - y0);
      const qreal xRow = rowXBase(ln);
      for (uint32_t gi = 0; gi < ln.guide_count; ++gi) {
        const NullaVisGuide &g = snap.guides[ln.guide_offset + gi];
        const qreal gx =
            std::round(xRow + static_cast<qreal>(g.vis_col) * m_charWidth);
        if (gx < gw - 1.0 || gx > width() + 1.0) {
          continue;
        }
        painter->fillRect(QRectF(gx, y0, 1.0, gh),
                          g.is_active ? m_activeGuideColor : m_guideColor);
      }
    }
  }

  painter->setRenderHint(QPainter::TextAntialiasing, true);
  m_lastStyleKind = -1;
  m_lastStyleOverride = false;
  const qreal baselineDelta =
      (m_lineHeight - m_metrics.height()) * 0.5 + m_ascent;

  for (size_t i = 0; i < snap.line_count; ++i) {
    const NullaVisLine &ln = snap.lines[i];
    const qreal y =
        kPadTop + static_cast<qreal>(firstRow + i) * m_lineHeight - m_contentY;
    if (y + m_lineHeight < 0.0 || y > height()) {
      continue;
    }
    drawLineText(painter, snap, ln, rowXBase(ln), y + baselineDelta, nullptr);
  }

  if (!m_preedit.isEmpty()) {
    const qreal px =
        gw + m_cursorRect.x();
    const qreal py = m_cursorRect.y();
    const qreal pw = qMax(4.0, m_metrics.horizontalAdvance(m_preedit));
    painter->fillRect(QRectF(px, py, pw, m_lineHeight), m_selectionColor);
    painter->setFont(m_font);
    painter->setPen(m_textColor);
    painter->drawText(QPointF(px, py + baselineDelta), m_preedit);
    painter->fillRect(QRectF(px, py + m_lineHeight - 1.5, pw, 1.5),
                      m_caretSelectionColor);
  }

  painter->restore();
}
