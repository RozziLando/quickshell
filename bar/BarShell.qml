import QtQuick
import Quickshell
import qs.services

Scope {
    id: root

    property var lock: null

    BarStage {
        id: stage
        lock: root.lock
    }

    Variants {
        model: ["top", "bottom", "left", "right"]

        Reserve {
            required property string modelData
            edge: modelData
            screen: stage.screen
            size: modelData === stage.barEdge && stage.reserving ? stage.extent
                : stage.fullscreen ? 0 : stage.frameSize
        }
    }

    Variants {
        model: stage.frameOn && Theme.frameAllScreens
            ? Quickshell.screens.filter(function (s) { return s !== stage.screen }) : []

        Scope {
            id: extra
            required property var modelData

            ScreenFrame {
                id: frame
                screen: extra.modelData
                frameSize: stage.frameSize
                frameRadius: stage.concentric
            }

            Variants {
                model: ["top", "bottom", "left", "right"]

                Reserve {
                    required property string modelData
                    edge: modelData
                    screen: extra.modelData
                    size: frame.reserved
                }
            }
        }
    }
}
