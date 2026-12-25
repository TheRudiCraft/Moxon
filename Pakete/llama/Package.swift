// swift-tools-version:5.9
// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// llama.cpp als fertig gebaute Bibliothek aus den Veröffentlichungen des Projekts.
import PackageDescription

let package = Package(
  name: "llama",
  platforms: [.iOS(.v16)],
  products: [.library(name: "llama", targets: ["llama"])],
  targets: [
    .binaryTarget(
      name: "llama",
      url: "https://github.com/ggml-org/llama.cpp/releases/download/b13712/llama-b13712-xcframework.zip",
      checksum: "1575601ad1f097c7f301b9b342842203a3c3e32a5409ffe65fe4145ec62177db")
  ]
)
