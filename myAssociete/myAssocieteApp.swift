//
//  myAssocieteApp.swift
//  myAssociete
//
//  Created by Aboubacar Kanadji on 11/21/26.
//

import SwiftUI

@main
struct myAssocieteApp: App {
    @State private var store = AssociateStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
        }
    }
}
