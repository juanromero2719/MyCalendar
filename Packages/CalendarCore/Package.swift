// swift-tools-version: 6.0
import PackageDescription

// Núcleo compartido por la app iOS y el servidor: modelos, contrato de la API y
// cálculos puros (semana, layout del horario, estadísticas). Sin UI ni red,
// así compila y se prueba en Windows, Linux y macOS.
let package = Package(
    name: "CalendarCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CalendarCore", targets: ["CalendarCore"]),
    ],
    targets: [
        .target(name: "CalendarCore"),
        .testTarget(name: "CalendarCoreTests", dependencies: ["CalendarCore"]),
    ]
)
