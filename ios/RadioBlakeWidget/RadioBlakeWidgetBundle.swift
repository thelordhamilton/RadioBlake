import SwiftUI
import WidgetKit

@main
struct RadioBlakeWidgetBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOSApplicationExtension 18.0, *) {
            modernBundle()
        } else {
            RadioBlakePlayerWidget()
        }
    }

    @available(iOSApplicationExtension 18.0, *)
    @WidgetBundleBuilder
    private func modernBundle() -> some Widget {
        RadioBlakePlayerWidget()
        RadioBlakePlayPauseControl()
        RadioBlakeNextControl()
        RadioBlakePreviousControl()
        RadioBlakeOpenControl()
    }
}
