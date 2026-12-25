// swift-tools-version: 5.9
import PackageDescription

// Nur zum Testen der Logik in App/Kern ohne Xcode (`swift test` auf Linux oder Mac).
// Die App selbst entsteht aus project.yml.
let package = Package(
  name: "Kern",
  targets: [
    .target(name: "Kern", path: "App/Kern"),
    .testTarget(name: "KernTests", dependencies: ["Kern"], path: "Tests/KernTests"),
  ]
)
