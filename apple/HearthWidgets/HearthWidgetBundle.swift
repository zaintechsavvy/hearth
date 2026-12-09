import SwiftUI
import WidgetKit

@main
struct HearthWidgetBundle: WidgetBundle {
    var body: some Widget {
        HomeWidgets().body
        HearthControls().body
        HearthLiveActivity()
    }
}

struct HomeWidgets: WidgetBundle {
    var body: some Widget {
        HomeWidget()
        DeviceWidget()
        GarageWidget()
        LockWidget()
        ThermostatWidget()
        CameraWidget()
        SceneWidget()
        RoomWidget()
        NowPlayingWidget()
        ActivityWidget()
    }
}

struct HearthControls: WidgetBundle {
    var body: some Widget {
        PowerControl()
        GarageControl()
        LockControl()
        SceneControl()
        ThermostatControl()
        PresetControl()
    }
}
