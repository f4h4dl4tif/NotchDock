import SwiftUI

/// The macOS 27 SDK exposes `@State` as a macro whose plugin ships only with Xcode.
/// Aliasing the underlying property-wrapper type lets this project build with the Command Line Tools alone.
typealias VState<Value> = SwiftUI.State<Value>
