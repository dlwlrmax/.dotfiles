import QtQuick

// Floating panel background: rounded on all corners, 8px below the bar islands
// (PanelHost handles the gap). No concave fillets anymore.
Rectangle {
    id: bg

    property Theme theme: ThemeStore
    topLeftRadius: theme.panelRadius
    topRightRadius: theme.panelRadius
    bottomLeftRadius: theme.panelRadius
    bottomRightRadius: theme.panelRadius
    color: theme.panelFloatingColor
    border.width: 1
    border.color: theme.islandBorder
}
