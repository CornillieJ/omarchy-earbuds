import QtQuick
import qs.Commons
import qs.Ui

Column {
  id: row

  property string label: ""
  property color foreground: Color.foreground
  property color dim: Qt.darker(foreground, 1.55)
  property string fontFamily: Style.font.family
  signal activated()

  PanelSeparator { foreground: row.foreground }

  CursorSurface {
    width: row.width
    hasCursor: mouse.containsMouse
    foreground: row.foreground
    implicitHeight: content.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: row.activated()
    }

    Row {
      id: content
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)

      Text {
        textFormat: Text.PlainText
        width: parent.width - key.width
        text: row.label
        color: row.foreground
        opacity: 0.75
        font.family: row.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Text {
        id: key
        textFormat: Text.PlainText
        text: "P"
        color: row.dim
        font.family: row.fontFamily
        font.pixelSize: Style.font.caption
        anchors.verticalCenter: parent.verticalCenter
      }
    }
  }
}
