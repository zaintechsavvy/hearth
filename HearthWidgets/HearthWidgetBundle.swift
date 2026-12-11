import SwiftUI
import WidgetKit

@main
struct HearthWidgetBundle: WidgetBundle {
    var body: some Widget {
        HearthWidget()
        AccessoryControl()
        DoorControl()
        SceneControl()
        HearthLiveActivity()
    }
}
