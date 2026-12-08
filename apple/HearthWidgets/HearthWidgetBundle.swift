import SwiftUI
import WidgetKit

@main
struct HearthWidgetBundle: WidgetBundle {
    var body: some Widget {
        PowerControl()
        GarageControl()
        LockControl()
        SceneControl()
    }
}
