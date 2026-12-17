import SwiftUI

struct MenuBarLabel: View {
    let store: PRStore

    var body: some View {
        let count = store.unseenCount
        if count > 0 {
            HStack(spacing: 2) {
                Image(nsImage: MenuBarIcon.image)
                Text("\(count)")
            }
        } else {
            Image(nsImage: MenuBarIcon.image)
        }
    }
}
