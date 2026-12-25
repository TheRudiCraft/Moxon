// swift-tools-version:5.9
// llama.cpp als fertig gebaute Bibliothek aus den Veröffentlichungen des Projekts.
import PackageDescription

let package = Package(
  name: "llama",
  platforms: [.iOS(.v18)],
  products: [.library(name: "llama", targets: ["llama"])],
  targets: [
    .binaryTarget(
      name: "llama",
      url: "https://github.com/ggml-org/llama.cpp/releases/download/b13712/llama-b13712-xcframework.zip",
      checksum: "1575601ad1f097c7f301b9b342842203a3c3e32a5409ffe65fe4145ec62177db")
  ]
)
