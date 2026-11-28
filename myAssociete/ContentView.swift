//
//  ContentView.swift
//  myAssociete
//
//  Created by Aboubacar Kanadji on 11/21/26.
//

import SwiftUI

struct ContentView: View {
    @Bindable var store: AssociateStore

    var body: some View {
        TabView {
            LeadsInboxView(store: store)
                .tabItem {
                    Label("Leads", systemImage: "message")
                }

            AppointmentsBoardView(store: store)
                .tabItem {
                    Label("Appointments", systemImage: "calendar")
                }

            SettingsView(store: store)
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
        }
    }
}

#Preview {
    ContentView(store: AssociateStore())
}
