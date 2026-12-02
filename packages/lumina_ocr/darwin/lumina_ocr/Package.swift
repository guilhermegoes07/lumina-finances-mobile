// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "lumina_ocr",
  platforms: [
    .iOS("15.0"),
    .macOS("12.0"),
  ],
  products: [
    .library(name: "lumina-ocr", targets: ["lumina_ocr"])
  ],
  dependencies: [],
  targets: [
    .target(
      name: "lumina_ocr",
      dependencies: []
    )
  ]
)
