//
//  myAssocieteApp.swift
//  myAssociete
//
//  Created by Aboubacar Kanadji on 11/21/26.
//

import SwiftUI

@main
struct myAssocieteApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
