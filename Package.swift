// swift-tools-version: 6.1
// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import PackageDescription

// Nur zum Testen der Logik in App/Kern ohne Xcode (`swift test` auf Linux oder Mac).
// Die App selbst entsteht aus project.yml, die Fassungen müssen dieselben sein.
let package = Package(
  name: "Kern",
  platforms: [.macOS(.v15)],
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-cmark.git", exact: "0.9.0"),
    .package(url: "https://github.com/PhraseHQ/SwaTex.git", exact: "0.6.0"),
  ],
  targets: [
    .target(
      name: "Kern",
      dependencies: [
        .product(name: "cmark-gfm", package: "swift-cmark"),
        .product(name: "cmark-gfm-extensions", package: "swift-cmark"),
        .product(name: "SwaTex", package: "SwaTex"),
      ],
      path: "App/Kern"),
    .testTarget(
      name: "KernTests", dependencies: ["Kern"], path: "Tests/KernTests",
      exclude: ["Listen"]),
  ],
  swiftLanguageModes: [.v5]
)
