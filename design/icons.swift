// Draws the Kopi icon candidates to PNG files. Run through design/render.sh.
// Each icon is one custom shape cut by negative space, two tones, nothing stuck on top.
import SwiftUI
import AppKit

func rgb(_ hex: Int) -> Color {
    Color(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}
func v(_ colors: [Color]) -> LinearGradient { LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom) }

/// Marks are drawn around (0, 0) on a 1000-point field, then moved to the middle.
func centered(_ p: Path) -> Path { p.applying(.init(translationX: 500, y: 500)) }
func circle(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
func stroked(_ width: Double, cap: CGLineCap = .butt, _ build: (inout Path) -> Void) -> Path {
    var p = Path(); build(&p)
    return p.strokedPath(.init(lineWidth: width, lineCap: cap, lineJoin: .miter))
}

/// A coffee bean whose crease is a voice.
func bean() -> Path {
    let body = Path(ellipseIn: CGRect(x: -255, y: -335, width: 510, height: 670))
    let crease = stroked(66) {
        $0.move(to: CGPoint(x: 30, y: -390))
        $0.addCurve(to: CGPoint(x: -30, y: 390), control1: CGPoint(x: -260, y: -110), control2: CGPoint(x: 260, y: 110))
    }
    return centered(body.subtracting(crease).applying(.init(rotationAngle: .pi / 5.2)))
}

/// The ring a cup leaves behind, which is also a speech mark.
func ring() -> Path {
    var tail = Path()
    tail.move(to: CGPoint(x: 120, y: 270))
    tail.addCurve(to: CGPoint(x: 345, y: 360), control1: CGPoint(x: 190, y: 345), control2: CGPoint(x: 270, y: 372))
    tail.addCurve(to: CGPoint(x: 270, y: 130), control1: CGPoint(x: 290, y: 300), control2: CGPoint(x: 280, y: 215))
    tail.closeSubpath()
    return centered(circle(0, -10, 330).union(tail).subtracting(circle(26, -38, 188)))
}

/// Four lines of a lyric that stack into a cup.
func lines() -> Path {
    var bowl = Path(UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 250, bottomTrailingRadius: 250,
        topTrailingRadius: 34, style: .circular).path(in: CGRect(x: -330, y: -235, width: 480, height: 500)).cgPath)
    // A half ring standing just clear of the cup.
    let handle = circle(186, -54, 164).subtracting(circle(186, -54, 70))
        .subtracting(Path(CGRect(x: -500, y: -500, width: 686, height: 1000)))
    bowl = bowl.union(handle)
    for y in [-120.0, 12, 144] { bowl = bowl.subtracting(Path(CGRect(x: -500, y: y - 20, width: 1000, height: 40))) }
    return centered(bowl)
}

/// A letter K cut out of a full circle.
func kay() -> Path {
    let stem = Path(CGRect(x: -150, y: -400, width: 70, height: 800))
    let arms = stroked(74) {
        $0.move(to: CGPoint(x: 330, y: -350))
        $0.addLine(to: CGPoint(x: -62, y: 18))
        $0.addLine(to: CGPoint(x: 330, y: 350))
    }
    return centered(circle(0, 0, 335).subtracting(stem).subtracting(arms))
}

/// A speech bubble filled to a pouring line.
func pour() -> Path {
    var tail = Path()
    tail.move(to: CGPoint(x: -250, y: 150))
    tail.addCurve(to: CGPoint(x: -335, y: 345), control1: CGPoint(x: -255, y: 245), control2: CGPoint(x: -290, y: 310))
    tail.addCurve(to: CGPoint(x: -80, y: 290), control1: CGPoint(x: -240, y: 355), control2: CGPoint(x: -150, y: 330))
    tail.closeSubpath()
    let wave = stroked(60) {
        $0.move(to: CGPoint(x: -420, y: 40))
        $0.addCurve(to: CGPoint(x: 0, y: -10), control1: CGPoint(x: -270, y: -120), control2: CGPoint(x: -140, y: -120))
        $0.addCurve(to: CGPoint(x: 420, y: -60), control1: CGPoint(x: 140, y: 100), control2: CGPoint(x: 280, y: 90))
    }
    return centered(circle(0, -5, 330).union(tail).subtracting(wave))
}

/// One wave across the field, as a band to cut away.
func swell(_ y: Double, _ width: Double, rise: Double = 105, tilt: Double = -50, span: Double = 420) -> Path {
    stroked(width) {
        $0.move(to: CGPoint(x: -span, y: y - tilt))
        $0.addCurve(to: CGPoint(x: 0, y: y), control1: CGPoint(x: -span * 0.65, y: y - rise - tilt),
                    control2: CGPoint(x: -span * 0.33, y: y - rise))
        $0.addCurve(to: CGPoint(x: span, y: y + tilt), control1: CGPoint(x: span * 0.33, y: y + rise),
                    control2: CGPoint(x: span * 0.65, y: y + rise + tilt))
    }
}

func bubble() -> Path {
    var tail = Path()
    tail.move(to: CGPoint(x: -250, y: 150))
    tail.addCurve(to: CGPoint(x: -335, y: 345), control1: CGPoint(x: -255, y: 245), control2: CGPoint(x: -290, y: 310))
    tail.addCurve(to: CGPoint(x: -80, y: 290), control1: CGPoint(x: -240, y: 355), control2: CGPoint(x: -150, y: 330))
    tail.closeSubpath()
    return circle(0, -5, 330).union(tail)
}

func twinWaves() -> Path {
    centered(bubble().subtracting(swell(-80, 54)).subtracting(swell(100, 54)))
}
func tide() -> Path {
    centered(circle(0, 0, 335).subtracting(swell(-130, 42)).subtracting(swell(25, 58)).subtracting(swell(185, 74)))
}
/// Three free ribbons, thick in the middle of the stack.
func ribbons() -> Path {
    // Cut the spaces out of a circle, which leaves the three ribbons.
    var result = circle(0, 0, 350)
    for (y, width) in [(-355.0, 290.0), (-84, 62), (84, 62), (355, 290)] {
        result = result.subtracting(swell(y, width, rise: 125))
    }
    return centered(result)
}
/// A drop of coffee with waves in it.
func drop() -> Path {
    var body = Path()
    body.move(to: CGPoint(x: 0, y: -370))
    body.addCurve(to: CGPoint(x: 285, y: 85), control1: CGPoint(x: 90, y: -235), control2: CGPoint(x: 285, y: -80))
    body.addCurve(to: CGPoint(x: 0, y: 365), control1: CGPoint(x: 285, y: 245), control2: CGPoint(x: 160, y: 365))
    body.addCurve(to: CGPoint(x: -285, y: 85), control1: CGPoint(x: -160, y: 365), control2: CGPoint(x: -285, y: 245))
    body.addCurve(to: CGPoint(x: 0, y: -370), control1: CGPoint(x: -285, y: -80), control2: CGPoint(x: -90, y: -235))
    return centered(body.subtracting(swell(33, 56, rise: 88)).subtracting(swell(185, 54, rise: 95)))
}
/// A cup whose coffee is moving: a wave for a rim, one more through the middle.
func swellCup() -> Path {
    let bowl = Path(UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 300, bottomTrailingRadius: 300,
        topTrailingRadius: 20, style: .circular).path(in: CGRect(x: -320, y: -250, width: 640, height: 560)).cgPath)
    var above = Path()
    above.move(to: CGPoint(x: -450, y: -500))
    above.addLine(to: CGPoint(x: -450, y: -105))
    above.addCurve(to: CGPoint(x: 0, y: -150), control1: CGPoint(x: -290, y: -270), control2: CGPoint(x: -150, y: -270))
    above.addCurve(to: CGPoint(x: 450, y: -195), control1: CGPoint(x: 150, y: -30), control2: CGPoint(x: 290, y: -30))
    above.addLine(to: CGPoint(x: 450, y: -500))
    above.closeSubpath()
    return centered(bowl.subtracting(above).subtracting(swell(55, 60)))
}

struct Mark: Shape {
    var path: Path
    func path(in r: CGRect) -> Path { path.applying(.init(scaleX: r.width / 1000, y: r.height / 1000)) }
}

struct Icon: View {
    var mark: Path
    var ground: [Color]
    var ink: [Color]
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 186, style: .continuous)
        ZStack {
            v(ground)
            Mark(path: mark).fill(v(ink)).frame(width: 824, height: 824)
        }
        .frame(width: 824, height: 824)
        .clipShape(shape)
        .overlay(shape.strokeBorder(v([.white.opacity(0.22), .white.opacity(0.03), .white.opacity(0.08)]), lineWidth: 4))
        .shadow(color: .black.opacity(0.35), radius: 22, y: 16)
        .frame(width: 1024, height: 1024)
    }
}

@main
enum Render {
    @MainActor static func main() {
        let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        func save(_ view: some View, _ name: String, _ px: CGFloat, base: CGFloat = 1024) {
            let r = ImageRenderer(content: view)
            r.scale = px / base
            guard let img = r.cgImage, let data = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else { return }
            try! data.write(to: out.appendingPathComponent(name + ".png"))
        }
        let night = [rgb(0x050302), rgb(0x3B1D0E)], cream = [rgb(0xFFF8EE), rgb(0xF0CDA2)]
        let sea = [rgb(0x040605), rgb(0x0F2F26)], foam = [rgb(0xF4FFF8), rgb(0xBDE8D2)]
        let deep = [rgb(0x020309), rgb(0x0B2352)], ice = [rgb(0xFFFFFF), rgb(0xBBD6FF)]
        let all: [(String, Path, [Color], [Color])] = [
            ("pour", pour(), sea, foam),
            ("twin", twinWaves(), night, cream),
            ("tide", tide(), deep, ice),
            ("ribbons", ribbons(), [rgb(0xE2672C), rgb(0xB63E16)], [rgb(0xFFF6EA), rgb(0xFFE3C4)]),
            ("drop", drop(), night, cream),
            ("swellcup", swellCup(), sea, foam),
        ]
        for (name, mark, ground, ink) in all {
            let icon = Icon(mark: mark, ground: ground, ink: ink)
            for px in [384, 64, 32] { save(icon, "app-\(name)-\(px)", CGFloat(px)) }
            // The chosen icon (E2, tide) also gets every size an .icns file needs.
            if name == "tide" {
                for px in [16, 32, 64, 128, 256, 512, 1024] { save(icon, "icns-\(px)", CGFloat(px)) }
                save(Mark(path: mark).fill(.black).frame(width: 1000, height: 1000).scaleEffect(1.3)
                    .frame(width: 1000, height: 1000), "menu-bar", 36, base: 1000)
            }
            // The same shape, larger in its frame, for the menu bar.
            save(Mark(path: mark).fill(.black).frame(width: 1000, height: 1000).scaleEffect(1.28)
                .frame(width: 1000, height: 1000), "menu-\(name)", 44, base: 1000)
        }
        let sheet = VStack(spacing: 18) {
            HStack(spacing: 4) { ForEach(all.indices, id: \.self) { Icon(mark: all[$0].1, ground: all[$0].2, ink: all[$0].3).scaleEffect(0.25).frame(width: 256, height: 256) } }
            HStack(spacing: 70) { ForEach(all.indices, id: \.self) { Mark(path: all[$0].1).fill(.black).frame(width: 60, height: 60) } }
        }.padding(20).background(Color(white: 0.82))
        save(sheet, "sheet", 1600, base: 1600)
        print("icons drawn")
    }
}
