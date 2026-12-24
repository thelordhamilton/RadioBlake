import SwiftUI
import WidgetKit

@main
struct RadioBlakeWidgetBundle: WidgetBundle {
    var body: some Widget {
        RadioBlakePlayerWidget()
        RadioBlakePlayPauseControl()
        RadioBlakeNextControl()
        RadioBlakePreviousControl()
        RadioBlakeOpenControl()
    }
}
