// swift-tools-version: 6.2
// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import PackageDescription

// Lässt den echten KI-Teil der App (App/Kern, App/KI) ohne Oberfläche gegen das echte Modell
// laufen, auf Linux mit dem Prozessor. Siehe .github/workflows/pruefung.yml.
// Die Fassungen müssen dieselben sein wie in project.yml.
let package = Package(
  name: "Pruefung",
  platforms: [.macOS(.v15)],
  dependencies: [
    .package(
      url: "https://github.com/ml-explore/mlx-swift-lm.git",
      revision: "e1862000dc1abe22317b907bf56ca84e1d23ee01", traits: []),
    .package(url: "https://github.com/huggingface/swift-transformers.git", exact: "1.4.0"),
    .package(url: "https://github.com/swiftlang/swift-cmark.git", exact: "0.9.0"),
    .package(url: "https://github.com/PhraseHQ/SwaTex.git", exact: "0.6.0"),
  ],
  targets: [
    .executableTarget(
      name: "Pruefung",
      dependencies: [
        .product(name: "MLXVLM", package: "mlx-swift-lm"),
        .product(name: "Tokenizers", package: "swift-transformers"),
        .product(name: "cmark-gfm", package: "swift-cmark"),
        .product(name: "cmark-gfm-extensions", package: "swift-cmark"),
        .product(name: "SwaTex", package: "SwaTex"),
      ],
      swiftSettings: [.swiftLanguageMode(.v5)])
  ]
)
