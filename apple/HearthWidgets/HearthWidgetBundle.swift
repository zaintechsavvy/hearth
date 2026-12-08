import SwiftUI
import WidgetKit

@main
struct HearthWidgetBundle: WidgetBundle {
    var body: some Widget {
        HomeWidget()
        GarageStatusWidget()
        LockStatusWidget()
        TemperatureWidget()
        PowerControl()
        GarageControl()
        LockControl()
        SceneControl()
        HearthLiveActivity()
    }
}
