import QtQuick
import qs.common
import qs.services

// Draws a picture for the login screen and saves it, once, behind the
// wallpaper where it isn't seen: the wallpaper as the lock screen shows it
// (blurred, at a quarter of the screen's size), or your own picture, small
// and square (services/LoginScreen.qml)
Item {
    id: root

    required property string screenName
    // (the screen's scale: a picture saved is that much larger)
    required property real density
    readonly property bool mine: LoginScreen.drawing === "picture"
    readonly property Item picture: mine ? face : backdrop.picture

    Backdrop {
        id: backdrop
        anchors.fill: parent
        screenName: root.mine ? "" : root.screenName
        onReadyChanged: if (ready && !root.mine) save.restart()
        onFailedChanged: if (failed && !root.mine) LoginScreen.drawn("")
    }

    Image {
        id: face
        width: 256
        height: 256
        visible: root.mine
        source: root.mine ? "file://" + LoginScreen.picture : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(512, 512)
        mipmap: true
        asynchronous: true
        cache: false
        onStatusChanged: {
            if (status === Image.Ready) save.restart();
            else if (status === Image.Error) LoginScreen.drawn("");
        }
    }

    // (once it is all on the screen)
    Timer {
        id: save
        interval: 500
        onTriggered: {
            const file = LoginScreen.cache + "/login-" + LoginScreen.drawing + ".png";
            const done = root.picture.grabToImage(result => LoginScreen.drawn(result.saveToFile(file) ? file : ""),
                                                  Qt.size(Math.round(root.picture.width / root.density), Math.round(root.picture.height / root.density)));
            if (!done) LoginScreen.drawn("");
        }
    }
}
