#include "editor_backend.h"
#include "editor_view.h"
#include "tab_session.h"
#include "update_manager.h"

#if defined(Q_OS_WIN)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>

#include <QGuiApplication>
#include <shobjidl.h>
#else
#include <QApplication>
#endif
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QIcon>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocalServer>
#include <QLocalSocket>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QtEnvironmentVariables>
#include <QtGlobal>

#ifndef NULLA_APP_VERSION
#define NULLA_APP_VERSION "0.4.11"
#endif

static QString ipcServerName() {
  QString user = qEnvironmentVariable("USER");
  if (user.isEmpty()) {
    user = qEnvironmentVariable("USERNAME");
  }
  const QByteArray digest =
      QCryptographicHash::hash(user.toUtf8(), QCryptographicHash::Sha1)
          .toHex()
          .left(12);
  return QStringLiteral("nulla-ipc-") + QString::fromLatin1(digest);
}

static QStringList resolveCliPaths(const QStringList &args) {
  QStringList paths;
  for (int i = 1; i < args.size(); ++i) {
    const QString &arg = args.at(i);
    if (arg.isEmpty()) {
      continue;
    }
    QString path = arg;
    const QUrl url(arg);
    if (url.isValid() && url.isLocalFile()) {
      path = url.toLocalFile();
    }
    paths.append(QFileInfo(path).absoluteFilePath());
  }
  return paths;
}

static int readOpenFileModeSetting() {
  const QString cfgDir =
      QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
  const QString iniPath =
      QDir(cfgDir).filePath(QStringLiteral("nulla/settings.ini"));
  QSettings s(iniPath, QSettings::IniFormat);
  s.beginGroup(QStringLiteral("editor"));
  const int mode =
      s.value(QStringLiteral("open_file_mode"), EditorBackend::OpenInNewTab)
          .toInt();
  s.endGroup();
  return mode == EditorBackend::OpenInNewWindow ? EditorBackend::OpenInNewWindow
                                                : EditorBackend::OpenInNewTab;
}

static bool sendFilesToRunningInstance(const QString &serverName,
                                       const QStringList &paths) {
  QLocalSocket socket;
  socket.connectToServer(serverName);
  if (!socket.waitForConnected(400)) {
    return false;
  }
  QByteArray payload = QJsonDocument(QJsonArray::fromStringList(paths))
                           .toJson(QJsonDocument::Compact);
  payload.append('\n');
  socket.write(payload);
  socket.flush();
  while (socket.bytesToWrite() > 0) {
    if (!socket.waitForBytesWritten(1500)) {
      return false;
    }
  }
  if (!socket.waitForReadyRead(1500)) {
    return false;
  }
  socket.disconnectFromServer();
  return true;
}

#if defined(Q_OS_LINUX)
static bool isWaylandSession() {
  if (qEnvironmentVariableIsEmpty("WAYLAND_DISPLAY")) {
    return false;
  }
  const QString qpa = qEnvironmentVariable("QT_QPA_PLATFORM").toLower();
  return qpa.isEmpty() || qpa.contains(QLatin1String("wayland"));
}

static void configureWaylandRenderer() {
  if (!isWaylandSession()) {
    return;
  }
  if (qEnvironmentVariableIsEmpty("QSG_RENDER_LOOP")) {
    qputenv("QSG_RENDER_LOOP", "basic");
  }
  const QString rhiEnv = qEnvironmentVariable("QSG_RHI_BACKEND").toLower();
  if (rhiEnv == QLatin1String("vulkan")) {
    QQuickWindow::setGraphicsApi(QSGRendererInterface::Vulkan);
  } else if (rhiEnv == QLatin1String("opengl") &&
             !qEnvironmentVariableIsEmpty("NULLA_USE_GPU")) {
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
  } else if (rhiEnv.isEmpty() || rhiEnv == QLatin1String("opengl") ||
             rhiEnv == QLatin1String("software")) {
    qputenv("QSG_RHI_BACKEND", "software");
    QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
  }
}
#endif

int main(int argc, char *argv[]) {
#if defined(Q_OS_LINUX)
  configureWaylandRenderer();
#endif
#if defined(Q_OS_WIN)
  SetCurrentProcessExplicitAppUserModelID(L"Nulla.Editor");
  QGuiApplication app(argc, argv);
#else
  QApplication app(argc, argv);
#endif
  app.setApplicationName(QStringLiteral("Nulla"));
  app.setApplicationVersion(QStringLiteral(NULLA_APP_VERSION));
  app.setOrganizationName(QStringLiteral("Nulla"));
#if defined(Q_OS_LINUX)
  if (!QStandardPaths::locate(QStandardPaths::ApplicationsLocation,
                              QStringLiteral("nulla.desktop"))
           .isEmpty()) {
    app.setDesktopFileName(QStringLiteral("nulla"));
  }
#endif
  app.setWindowIcon(QIcon(QStringLiteral(":/assets/nulla.svg")));

  const QString serverName = ipcServerName();
  const QStringList initialFiles = resolveCliPaths(app.arguments());
  if (!initialFiles.isEmpty() &&
      readOpenFileModeSetting() == EditorBackend::OpenInNewTab &&
      sendFilesToRunningInstance(serverName, initialFiles)) {
    return 0;
  }

  QQuickStyle::setStyle(QStringLiteral("Basic"));

  qmlRegisterType<EditorBackend>("Nulla", 1, 0, "EditorBackend");
  qmlRegisterType<NullaEditorView>("Nulla", 1, 0, "NullaEditorView");
  qmlRegisterUncreatableType<TabSession>(
      "Nulla", 1, 0, "TabSession", QStringLiteral("Managed by EditorBackend"));
  qmlRegisterUncreatableType<TabModel>(
      "Nulla", 1, 0, "TabModel", QStringLiteral("Managed by EditorBackend"));
  qmlRegisterUncreatableType<UpdateManager>(
      "Nulla", 1, 0, "UpdateManager",
      QStringLiteral("Managed by EditorBackend"));

  QQmlApplicationEngine engine;
  engine.rootContext()->setContextProperty(QStringLiteral("initialFilesArg"),
                                           initialFiles);
  engine.load(QUrl(QStringLiteral("qrc:/qml/main.qml")));
  if (engine.rootObjects().isEmpty()) {
    return 1;
  }

  QPointer<EditorBackend> backend =
      engine.rootObjects().first()->findChild<EditorBackend *>();

  QLocalServer ipcServer;
  QObject::connect(&app, &QCoreApplication::aboutToQuit, &ipcServer,
                   &QLocalServer::close);
  QObject::connect(
      &ipcServer, &QLocalServer::newConnection, &app,
      [&ipcServer, &app, backend]() {
        while (QLocalSocket *client = ipcServer.nextPendingConnection()) {
          QObject::connect(client, &QLocalSocket::disconnected, client,
                           &QObject::deleteLater);
          QObject::connect(
              client, &QLocalSocket::readyRead, client,
              [client, &app, backend]() {
                QByteArray buf = client->property("ipcBuffer").toByteArray();
                const QByteArray chunk = client->readAll();
                if (buf.size() + chunk.size() > 1024 * 1024) {
                  client->disconnectFromServer();
                  return;
                }
                buf.append(chunk);
                const int nl = buf.indexOf('\n');
                if (nl < 0) {
                  client->setProperty("ipcBuffer", buf);
                  return;
                }
                const QByteArray line = buf.left(nl).trimmed();
                client->setProperty("ipcBuffer", buf.mid(nl + 1));
                QStringList files;
                if (!line.isEmpty()) {
                  const QJsonDocument doc = QJsonDocument::fromJson(line);
                  if (doc.isArray()) {
                    const QJsonArray arr = doc.array();
                    for (const QJsonValue &v : arr) {
                      if (v.isString()) {
                        files.append(v.toString());
                      }
                    }
                  }
                }
                client->write("OK\n");
                client->flush();
                client->disconnectFromServer();
                if (!files.isEmpty() && backend) {
                  QTimer::singleShot(0, &app, [backend, files]() {
                    if (backend) {
                      backend->openExternalFiles(files);
                    }
                  });
                }
              });
        }
      });

  auto tryListenIpc = [&ipcServer, &serverName](int probeMs) {
    if (ipcServer.isListening()) {
      return true;
    }
    QLocalSocket probe;
    probe.connectToServer(serverName);
    if (probe.waitForConnected(probeMs)) {
      probe.disconnectFromServer();
      return false;
    }
    QLocalServer::removeServer(serverName);
    return ipcServer.listen(serverName);
  };

  if (!tryListenIpc(150)) {
    QTimer::singleShot(600, &app,
                       [tryListenIpc]() { tryListenIpc(50); });
  }

  return app.exec();
}
