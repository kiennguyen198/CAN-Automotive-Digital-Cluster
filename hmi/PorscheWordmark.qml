import QtQuick

Image {
    property color color: "black"
    width: 135
    height: 18
    source: color.hslLightness > 0.5 ? "brands/porsche-wordmark-night.svg" : "brands/porsche-wordmark.svg"
    sourceSize.width: Math.ceil(width * Screen.devicePixelRatio * 2)
    fillMode: Image.PreserveAspectFit
    mipmap: true
    Accessible.name: "Porsche"
}
