import CoreText
import PowerstageCore
import SwiftUI

typealias Color = SwiftUI.Color

/// The unit of hud.css. Larger than in the browser, because a TV is watched from across the room.
let u: CGFloat = 1.15
let red = Color(red: 235 / 255, green: 10 / 255, blue: 30 / 255)
let ink = Color(red: 9 / 255, green: 12 / 255, blue: 17 / 255)
let muted = Color(red: 185 / 255, green: 194 / 255, blue: 206 / 255)
let grey = Color(red: 57 / 255, green: 66 / 255, blue: 79 / 255)
let panel = ink.opacity(0.82)

enum Face: String { case demiBold = "DemiBold", bold = "Bold", heavyItalic = "HeavyItalic" }

/// tvOS has no Avenir Next Condensed; 0.8 is its width relative to Avenir Next.
private func condensed(_ face: Face, size: CGFloat) -> Font {
  #if os(tvOS)
    var narrow = CGAffineTransform(scaleX: 0.8, y: 1)
    return Font(CTFontCreateWithName("AvenirNext-\(face.rawValue)" as CFString, size, &narrow))
  #else
    return Font(CTFontCreateWithName("AvenirNextCondensed-\(face.rawValue)" as CFString, size, nil))
  #endif
}

extension View {
  /// As tall as its size, like the line height of 1 in hud.css.
  func type(_ size: CGFloat, _ face: Face = .bold) -> some View {
    font(condensed(face, size: size * u))
      .lineLimit(1)
      .fixedSize()
      .frame(height: size * u)
  }

  func panelled(_ color: Color = panel) -> some View { background(color, in: .rect(cornerRadius: 4 * u)) }
}

struct Label: View {
  let text: String
  var color = muted

  var body: some View { Text(text.uppercased()).type(18, .demiBold).tracking(1.8 * u).foregroundStyle(color) }
}

public struct HudView: View {
  let hud: Hud

  public init(hud: Hud) { self.hud = hud }

  public var body: some View {
    #if os(tvOS)
    content
    #else
    GeometryReader { area in
      let scale = max(0.01, min(area.size.width / 1600, area.size.height / 900))
      content
        .frame(width: area.size.width / scale, height: area.size.height / scale)
        .scaleEffect(scale, anchor: .topLeading)
    }
    #endif
  }

  private var content: some View {
    ZStack {
      Color(red: 11 / 255, green: 20 / 255, blue: 34 / 255).opacity(hud.cut).ignoresSafeArea()
      if hud.mode == .driving || hud.mode == .paused { DriveScreen(hud: hud) }
      switch hud.mode {
      case .title:
        Group {
          switch hud.screen {
          case .title: TitleScreen(hud: hud)
          case .career: CareerScreen(hud: hud)
          case .garage: GarageScreen(hud: hud)
          case .report: ReportScreen(hud: hud)
          case .deals: DealsScreen(hud: hud)
          case .daily: DailyScreen(hud: hud)
          case .driver: DriverScreen(hud: hud)
          case .reset: ResetScreen(hud: hud)
          case .seasons: SeasonsScreen(hud: hud)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      case .paused: PausedScreen(hud: hud)
      case .finished where hud.screen == .report: ReportScreen(hud: hud).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      case .finished: FinishScreen(hud: hud).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      case .loading: LoadingScreen(hud: hud)
      case .replay: ReplayScreen(hud: hud).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      case .driving: EmptyView()
      }
    }
    .foregroundStyle(.white)
    .environment(\.colorScheme, .dark)
  }
}

private struct DriveScreen: View {
  let hud: Hud

  var body: some View {
    ZStack {
      StagePanel(hud: hud).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      VStack(spacing: 8 * u) {
        NotesRow(hud: hud)
        Announcements(hud: hud)
      }
      .frame(maxHeight: .infinity, alignment: .top)
      if hud.isTrial { TrialPanel(hud: hud).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading) }
      Dash(hud: hud).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }
  }
}

private struct TrialPanel: View {
  let hud: Hud

  var body: some View {
    let handling = HANDLINGS[hud.trial.handling]
    VStack(alignment: .leading, spacing: 12 * u) {
      HStack(spacing: 6 * u) {
        ForEach(HANDLINGS.indices, id: \.self) { index in
          let isPicked = index == hud.trial.handling
          Text("\(index + 1)").type(24).foregroundStyle(isPicked ? ink : .white).frame(width: 40 * u, height: 40 * u)
            .background(isPicked ? .white : .white.opacity(0.1), in: .rect(cornerRadius: 3 * u))
        }
      }
      Text(handling.name.uppercased()).type(44, .heavyItalic)
      Text(handling.effect).type(23, .demiBold)
      Text("\(hud.trial.car.shortName), \(hud.stage.definition.name)").type(23, .demiBold).foregroundStyle(muted)
      Legend(rows: [[("LB RB", "Handling"), ("← →", "Car"), ("↑ ↓", "Map"), ("B", "Back 6 s")]])
    }
    .padding(.vertical, 16 * u)
    .padding(.horizontal, 20 * u)
    .panelled()
  }
}

private struct ReplayScreen: View {
  let hud: Hud

  var body: some View {
    HStack(spacing: 24 * u) {
      Text("REPLAY").type(44, .heavyItalic)
      Text(hud.time).type(44)
      Legend(rows: [[("Y", "Camera"), ("B", "Back")]])
    }
    .padding(.vertical, 12 * u)
    .padding(.horizontal, 20 * u)
    .panelled()
  }
}

struct MedalIcon: View {
  let medal: Medal
  let size: CGFloat

  var body: some View {
    let color = switch medal {
    case .gold: Color(red: 0.96, green: 0.72, blue: 0.14)
    case .silver: Color(red: 0.66, green: 0.7, blue: 0.76)
    case .bronze: Color(red: 0.76, green: 0.46, blue: 0.25)
    }
    Image(systemName: "medal.fill").font(.system(size: size * u)).foregroundStyle(color)
  }
}

private struct StagePanel: View {
  let hud: Hud

  var body: some View {
    VStack(alignment: .leading, spacing: 8 * u) {
      HStack(alignment: .top, spacing: 28 * u) {
        cell("Distance") {
          HStack(alignment: .firstTextBaseline, spacing: 5 * u) {
            Text(hud.distance).type(44)
            Text("km").type(19).foregroundStyle(muted)
          }
        }
        cell("Stage time") { Text(hud.time).type(44) }
        if hud.place == nil { gap }
      }
      .padding(.vertical, 12 * u)
      .padding(.horizontal, 20 * u)
      .panelled()
      if let place = hud.place {
        HStack(alignment: .top, spacing: 28 * u) {
          cell("Place") { Text("\(place)").type(44) }
          gap
        }
        .padding(.vertical, 12 * u)
        .padding(.horizontal, 20 * u)
        .panelled()
      }
      if hud.isOffRoad { Label(text: "Off road", color: .white).padding(.vertical, 6 * u).padding(.horizontal, 14 * u).panelled(red) }
    }
  }

  @ViewBuilder private var gap: some View {
    if let tenths = hud.gapTenths {
      cell(hud.gapName) {
        Text((tenths < 0 ? "−" : tenths > 0 ? "+" : "") + String(format: "%.1f", Double(abs(tenths)) / 10)).type(44)
          .foregroundStyle(tenths < 0 ? green : tenths > 0 ? Color(red: 1, green: 0.54, blue: 0.56) : .white)
      }
    }
  }

  private func cell(_ name: String, @ViewBuilder figure: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 4 * u) {
      Label(text: name)
      figure()
    }
    .frame(minWidth: 108 * u, alignment: .leading)
  }
}

private struct NotesRow: View {
  let hud: Hud

  var body: some View {
    HStack(alignment: .top, spacing: 6 * u) {
      ForEach(Array(zip(hud.notes, hud.metres).enumerated()), id: \.element.0.id) { slot, entry in
        NoteCard(note: entry.0, metres: entry.1, isNext: slot == 0)
      }
    }
  }
}

private struct NoteCard: View {
  let note: PaceNote
  let metres: Int
  let isNext: Bool

  private var colors: (panel: Color, ink: Color) {
    if note.kind == .finish { return (.white, ink) }
    if note.kind == .hairpinLeft || note.kind == .hairpinRight { return (Color(red: 0.83, green: 0.06, blue: 0.12), .white) }
    return switch note.severity {
    case 1, 2: (Color(red: 0.83, green: 0.06, blue: 0.12), .white)
    case 3: (Color(red: 1, green: 0.48, blue: 0.08), Color(red: 0.11, green: 0.05, blue: 0))
    case 4: (Color(red: 1, green: 0.81, blue: 0.1), Color(red: 0.1, green: 0.08, blue: 0))
    case 5: (Color(red: 0.62, green: 0.84, blue: 0.17), Color(red: 0.05, green: 0.1, blue: 0))
    case 6: (Color(red: 0.07, green: 0.5, blue: 0.25), .white)
    default: (panel, .white)
    }
  }

  private var word: String {
    switch note.kind {
    case .left, .right: String(note.severity)
    case .crest: "CREST"
    case .jump: "JUMP"
    case .chicaneLeft, .chicaneRight: "CHICANE"
    case .hairpinLeft, .hairpinRight: "HAIRPIN"
    case .finish: "FINISH"
    }
  }

  var body: some View {
    let scale: CGFloat = isNext ? 1.9 : 1
    let isWord = note.severity == 0
    VStack(spacing: 4 * u) {
      HStack(spacing: (isNext ? 18 : 8) * u) {
        NoteIcon(note: note).frame(width: (isNext ? 94 : 46) * u, height: (isNext ? 94 : 46) * u)
        VStack(spacing: 4 * u) {
          Text(word).type(isWord ? (isNext ? 40 : 24) : 42 * scale)
          if note.isLong {
            Text("LONG").type(14).tracking(1.4 * u).foregroundStyle(ink).padding(.vertical, 2 * u).padding(.horizontal, 6 * u)
              .background(.white, in: .rect(cornerRadius: 2 * u))
          }
        }
      }
      .frame(height: (isNext ? 98 : 64) * u)
      Text("\(metres) m").type(isNext ? 30 : 19).foregroundStyle(isWord && !isNext ? muted : colors.ink)
    }
    .padding(.vertical, 8 * u)
    .padding(.horizontal, (isNext ? 24 : 14) * u)
    .frame(minWidth: (isNext ? 218 : 108) * u)
    .foregroundStyle(colors.ink)
    .panelled(colors.panel)
  }
}

/// The drawings of noteIcon in hud.ts.
private struct NoteIcon: View {
  let note: PaceNote

  var body: some View {
    Canvas { context, size in
      let (stroke, head, box) = drawing
      context.scaleBy(x: size.width / box.width, y: size.height / box.height)
      if note.kind == .left || note.kind == .chicaneRight || note.kind == .hairpinLeft {
        context.translateBy(x: box.width, y: 0)
        context.scaleBy(x: -1, y: 1)
      }
      context.translateBy(x: -box.minX, y: -box.minY)
      context.stroke(stroke, with: .foreground, style: StrokeStyle(lineWidth: 12, lineJoin: .round))
      context.fill(head, with: .foreground)
    }
  }

  private var drawing: (stroke: Path, head: Path, box: CGRect) {
    let hundred = CGRect(x: 0, y: 0, width: 100, height: 100)
    switch note.kind {
    case .crest:
      let hill = Path {
        $0.move(to: CGPoint(x: 8, y: 72))
        $0.addCurve(to: CGPoint(x: 50, y: 34), control1: CGPoint(x: 28, y: 72), control2: CGPoint(x: 32, y: 34))
        $0.addCurve(to: CGPoint(x: 92, y: 72), control1: CGPoint(x: 68, y: 34), control2: CGPoint(x: 72, y: 72))
      }
      return (hill, polygon([(50, 10), (64, 25), (36, 25)]), hundred)
    case .jump:
      let flight = Path {
        $0.move(to: CGPoint(x: 28, y: 46))
        $0.addCurve(to: CGPoint(x: 78, y: 38), control1: CGPoint(x: 42, y: 20), control2: CGPoint(x: 62, y: 16))
      }
      var head = polygon([(4, 90), (4, 80), (44, 58), (44, 90)])
      head.addPath(polygon([(92, 58), (64, 46), (86, 28)]))
      return (flight, head, hundred)
    case .chicaneLeft, .chicaneRight:
      let weave = Path {
        $0.move(to: CGPoint(x: 72, y: 94))
        $0.addLine(to: CGPoint(x: 72, y: 78))
        $0.addCurve(to: CGPoint(x: 28, y: 38), control1: CGPoint(x: 72, y: 54), control2: CGPoint(x: 28, y: 62))
        $0.addLine(to: CGPoint(x: 28, y: 32))
      }
      return (weave, polygon([(28, 4), (46, 32), (10, 32)]), hundred)
    case .hairpinLeft, .hairpinRight:
      let turn = Path {
        $0.move(to: CGPoint(x: 22, y: 94))
        $0.addLine(to: CGPoint(x: 22, y: 38))
        $0.addArc(center: CGPoint(x: 48, y: 38), radius: 26, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        $0.addLine(to: CGPoint(x: 74, y: 58))
      }
      return (turn, polygon([(74, 90), (56, 58), (92, 58)]), hundred)
    case .finish:
      let pole = Path {
        $0.move(to: CGPoint(x: 16, y: 96))
        $0.addLine(to: CGPoint(x: 16, y: 6))
      }
      let squares = (0..<12).filter { ($0 / 4 + $0 % 4).isMultiple(of: 2) }.map { CGRect(x: 22 + $0 % 4 * 18, y: 8 + $0 / 4 * 18, width: 18, height: 18) }
      return (pole, Path { $0.addRects(squares) }, hundred)
    case .left, .right:
      return bend
    }
  }

  private var bend: (stroke: Path, head: Path, box: CGRect) {
    let turns: [Int: Double] = [1: 160, 2: 135, 3: 105, 4: 75, 5: 50, 6: 28]
    let degrees: Double = turns[note.severity] ?? 75
    let angle: Double = degrees * Double.pi / 180
    let (radius, stem): (Double, Double) = (10 + Double(note.severity) * 3, 34)
    let (sine, cosine): (Double, Double) = (sin(angle), cos(angle))
    let arc = (x: radius * (1 - cosine), y: -stem - radius * sine)
    let end = (x: arc.x + sine * 16, y: arc.y - cosine * 16)
    let tip = (x: end.x + sine * 18, y: end.y - cosine * 18)
    let wings: [(Double, Double)] = [(end.x + cosine * 13, end.y + sine * 13), (end.x - cosine * 13, end.y - sine * 13)]
    let stroke = Path {
      $0.move(to: .zero)
      $0.addLine(to: CGPoint(x: 0, y: -stem))
      $0.addArc(center: CGPoint(x: radius, y: -stem), radius: radius, startAngle: .degrees(180), endAngle: .degrees(180 + degrees), clockwise: false)
      $0.addLine(to: CGPoint(x: end.x, y: end.y))
    }
    let xs: [Double] = [-7, tip.x, wings[0].0, wings[1].0, arc.x]
    let ys: [Double] = [0, tip.y, wings[0].1, wings[1].1, arc.y - 7]
    let (left, right, top, bottom) = (xs.min()!, xs.max()!, ys.min()!, ys.max()!)
    let size = max(right - left, bottom - top) + 6
    return (stroke, polygon([(tip.x, tip.y)] + wings), CGRect(x: (left + right - size) / 2, y: (top + bottom - size) / 2, width: size, height: size))
  }

  private func polygon(_ corners: [(Double, Double)]) -> Path {
    Path {
      $0.addLines(corners.map { CGPoint(x: $0.0, y: $0.1) })
      $0.closeSubpath()
    }
  }
}

private struct Announcements: View {
  let hud: Hud

  var body: some View {
    if let count = hud.count, hud.mode == .driving {
      let isReady = hud.throttle > 0.7 && hud.brake > 0.3
      VStack(spacing: 10 * u) {
        Text(count.uppercased()).type(170, .heavyItalic)
        if hud.isWaiting { Label(text: isReady ? "Let go of the brake on Go" : "Hold gas and brake for a launch start", color: isReady ? green : muted) }
      }
      .padding(.vertical, 12 * u).padding(.horizontal, 30 * u).frame(minWidth: 190 * u).panelled()
    }
    if let split = hud.split {
      HStack(spacing: 18 * u) {
        Label(text: split.name)
        Text(split.time).type(32)
        DeltaBadge(delta: split.delta)
      }
      .padding(10 * u)
      .padding(.leading, 8 * u)
      .panelled()
    }
    if let message = hud.message, hud.mode == .driving {
      Text(message.uppercased()).type(34).padding(.vertical, 12 * u).padding(.horizontal, 30 * u).panelled()
    }
  }
}

struct DeltaBadge: View {
  let delta: Delta

  var body: some View {
    let color = delta.sign.map { $0 < 0 ? Color(red: 0.05, green: 0.48, blue: 0.24) : red } ?? grey
    Text(delta.text).type(32).padding(.vertical, 4 * u).padding(.horizontal, 10 * u).background(color, in: .rect(cornerRadius: 3 * u))
  }
}

private struct Dash: View {
  let hud: Hud

  var body: some View {
    VStack(spacing: 14 * u) {
      RevBar(hud: hud).frame(height: 22 * u)
      HStack(alignment: .bottom) {
        VStack(spacing: 2 * u) {
          Label(text: "Gear")
          Text(hud.gear < 0 ? "R" : hud.gear == 0 ? "N" : String(hud.gear)).type(58).foregroundStyle(ink)
            .padding(.vertical, 6 * u).frame(minWidth: 62 * u).background(.white, in: .rect(cornerRadius: 3 * u))
        }
        Spacer()
        VStack(spacing: 2 * u) {
          Text(String(hud.speed)).type(108)
          Label(text: "km/h")
        }
        Spacer()
        HStack(spacing: 6 * u) {
          pedal(hud.brake, red)
          pedal(hud.throttle, .white)
        }
      }
    }
    .padding(.vertical, 16 * u)
    .padding(.horizontal, 18 * u)
    .frame(width: 390 * u)
    .panelled()
  }

  private func pedal(_ reach: Double, _ color: Color) -> some View {
    Color.white.opacity(0.14).frame(width: 11 * u, height: 92 * u)
      .overlay(alignment: .bottom) { color.frame(height: 92 * u * reach) }
  }
}

private struct RevBar: View {
  let hud: Hud

  var body: some View {
    let lit = hud.lit
    Canvas { context, size in
      let gap = 3 * u
      let width = (size.width - gap * CGFloat(Hud.segments - 1)) / CGFloat(Hud.segments)
      context.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.2126, d: 1, tx: 0.1063 * size.height, ty: 0))
      for segment in 0..<Hud.segments {
        let isHigh = segment >= 24
        let isRed = isHigh || lit >= Hud.segments - 2
        let color = segment < lit ? (isRed ? red : .white) : isHigh ? red.opacity(0.35) : .white.opacity(0.14)
        context.fill(Path(CGRect(x: CGFloat(segment) * (width + gap), y: 0, width: width, height: size.height)), with: .color(color))
      }
    }
  }
}

// MARK: Menus

struct MenuButton<Content: View>: View {
  let hud: Hud
  let item: MenuItem
  var color = grey
  @ViewBuilder let content: Content

  var body: some View {
    content
      .background(color, in: .rect(cornerRadius: 3 * u))
      .overlay {
        if hud.selection == item { RoundedRectangle(cornerRadius: 7 * u).strokeBorder(.white, lineWidth: 5 * u).padding(-9 * u) }
      }
  }
}

struct BigButton: View {
  let hud: Hud
  let item: MenuItem
  let title: String
  var isMain = false
  var isWide = false

  var body: some View {
    MenuButton(hud: hud, item: item, color: isMain ? red : grey) {
      Text(title.uppercased()).type(32).tracking(2.5 * u).padding(.vertical, 14 * u).padding(.horizontal, 34 * u)
        .frame(maxWidth: isWide ? .infinity : nil, alignment: .leading)
    }
    .padding(.vertical, 6 * u)
  }
}

struct SettingButton: View {
  let hud: Hud
  let item: MenuItem
  let name: String
  let value: String

  var body: some View {
    MenuButton(hud: hud, item: item, color: .white.opacity(0.1)) {
      HStack {
        Text(name).type(24, .demiBold).foregroundStyle(muted)
        Spacer(minLength: 12 * u)
        Text(value).type(24)
      }
      .padding(.vertical, 12 * u)
      .padding(.horizontal, 16 * u)
    }
  }
}

struct Legend: View {
  let rows: [[(key: String, action: String)]]

  var body: some View {
    VStack(alignment: .leading, spacing: 8 * u) {
      ForEach(rows.indices, id: \.self) { row in
        HStack(spacing: 20 * u) {
          ForEach(rows[row], id: \.key) { hint in
            HStack(spacing: 8 * u) {
              Text(hint.key).type(19).padding(.vertical, 5 * u).padding(.horizontal, 10 * u).overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: u))
              Text(hint.action).type(23, .demiBold).foregroundStyle(muted)
            }
          }
        }
      }
    }
  }
}

private struct TitleScreen: View {
  let hud: Hud

  var body: some View {
    VStack(alignment: .leading, spacing: 14 * u) {
      Text("POWERSTAGE").type(118, .heavyItalic)
      HStack(spacing: 16 * u) {
        BigButton(hud: hud, item: .career, title: "Career", isMain: true)
        BigButton(hud: hud, item: .daily, title: "Stage of the day")
        BigButton(hud: hud, item: .driver, title: "Trophies")
        BigButton(hud: hud, item: .trial, title: "Test drive")
      }
      Text("Or drive one stage for a best time.").type(26, .demiBold)
      LazyVGrid(columns: Array(repeating: GridItem(spacing: 10 * u), count: Hud.stagesInRow), spacing: 10 * u) {
        ForEach(hud.cards, id: \.id) { card in
          let isPicked = card.id == hud.stage
          MenuButton(hud: hud, item: .stage(card.id), color: isPicked ? .white : .white.opacity(0.1)) {
            VStack(alignment: .leading, spacing: 8 * u) {
              Text(card.name).type(26)
              Text(String(format: "\(card.place), %.1f km", card.kilometres)).type(20, .demiBold)
              HStack(spacing: 8 * u) {
                Text(card.best.map { "Best \(formatTime($0))" } ?? "No time yet").type(22)
                if let medal = card.medal { MedalIcon(medal: medal, size: 20) }
              }
            }
            .foregroundStyle(isPicked ? ink : .white)
            .padding(.vertical, 16 * u)
            .padding(.horizontal, 13 * u)
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      }
      BigButton(hud: hud, item: .start, title: "Drive stage")
      HStack(spacing: 14 * u) {
        SettingButton(hud: hud, item: .freeCar, name: "Car", value: hud.freeCar.shortName)
        SettingButton(hud: hud, item: .length, name: "Length", value: hud.length == .full ? "Full" : "Half")
        SettingButton(hud: hud, item: .night, name: "Time", value: hud.isNight ? "Night" : "Day")
        SettingButton(hud: hud, item: .ghost, name: "Ghost", value: hud.hasGhost ? "On" : "Off")
        SettingButton(hud: hud, item: .sound, name: "Sound", value: hud.hasSound ? "On" : "Off")
      }
      HStack(spacing: 28 * u) {
        MenuButton(hud: hud, item: .reset, color: .white.opacity(0.1)) {
          Text("Reset everything").type(24, .demiBold).foregroundStyle(muted).padding(.vertical, 12 * u).padding(.horizontal, 16 * u)
        }
        if hud.hasPad {
          Legend(rows: [
            [("LS", "Steer"), ("RT", "Throttle"), ("LT", "Brake"), ("A", "Handbrake")],
            [("Y", "Camera"), ("X", "Back to road"), ("View", "Restart"), ("Menu", "Pause")],
          ])
        } else {
          Text("Connect a game controller to drive.").type(26, .demiBold).foregroundStyle(muted)
        }
      }
      Text("Yaris from a model by vecarz (sketchfab.com/heynic), CC BY 4.0. Map data © OpenStreetMap contributors, ODbL. Turini heights IGN").type(17).opacity(0.75)
    }
    .frame(width: 1040 * u)
    .padding(.vertical, 26 * u)
    .padding(.horizontal, 32 * u)
    .panelled()
  }
}

private struct ResetScreen: View {
  let hud: Hud

  var body: some View {
    VStack(alignment: .leading, spacing: 16 * u) {
      Text("RESET EVERYTHING?").type(64, .heavyItalic)
      Text("Deletes your career, cars, money, trophies, best times and ghosts.").type(26, .demiBold)
      Text("Settings go back to standard. The career also resets on your other devices.").type(26, .demiBold)
      Text("This cannot be undone.").type(26, .demiBold)
      HStack(spacing: 16 * u) {
        BigButton(hud: hud, item: .title, title: "Keep everything")
        BigButton(hud: hud, item: .resetAll, title: "Reset everything", isMain: true)
      }
      Legend(rows: [[("A", "Select"), ("B", "Back")]])
    }
    .padding(.vertical, 26 * u)
    .padding(.horizontal, 32 * u)
    .panelled()
  }
}

private struct PausedScreen: View {
  let hud: Hud

  var body: some View {
    VStack(alignment: .leading, spacing: 8 * u) {
      Text("PAUSED").type(64, .heavyItalic)
      BigButton(hud: hud, item: .resume, title: "Resume", isMain: true, isWide: true)
      BigButton(hud: hud, item: .restart, title: hud.isCareerStage ? "Restart stage, 20 s penalty" : "Restart stage", isWide: true)
      BigButton(hud: hud, item: .leave, title: "Leave stage", isWide: true)
      HStack(spacing: 14 * u) {
        SettingButton(hud: hud, item: .ghost, name: "Ghost car", value: hud.hasGhost ? "On" : "Off")
        SettingButton(hud: hud, item: .sound, name: "Sound", value: hud.hasSound ? "On" : "Off")
      }
      .padding(.vertical, 6 * u)
      Legend(rows: [[("A", "Select"), ("B", "Resume")]])
    }
    .frame(width: 596 * u)
    .padding(.vertical, 26 * u)
    .padding(.horizontal, 32 * u)
    .panelled()
  }
}

private struct FinishScreen: View {
  let hud: Hud

  var body: some View {
    let finish = hud.finish
    VStack(alignment: .leading, spacing: 14 * u) {
      Label(text: "\(finish.name) finished")
      HStack(spacing: 18 * u) {
        Text(formatTime(finish.seconds)).type(96)
        DeltaBadge(delta: Delta(finish.seconds, best: finish.best))
        if let medal = finish.medal { MedalIcon(medal: medal, size: 64) }
      }
      Text(finish.best.map { finish.seconds < $0 ? "New best time" : "Best time \(formatTime($0))" } ?? "New best time").type(26, .demiBold)
      if let daily = finish.daily {
        Text("\(daily.streak) \(daily.streak == 1 ? "day" : "days") in a row\(daily.money > 0 ? ", \(formatMoney(daily.money))" : "")").type(26, .demiBold)
      }
      NewsList(news: finish.news)
      NextTrophy(hud: hud)
      HStack(spacing: 16 * u) {
        BigButton(hud: hud, item: .restart, title: "Run again", isMain: true)
        BigButton(hud: hud, item: .replay, title: "Replay")
        BigButton(hud: hud, item: .leave, title: hud.isDailyStage ? "Back" : "Change stage")
      }
      Legend(rows: [[("A", "Select"), ("B", hud.isDailyStage ? "Back" : "Change stage")]])
    }
    .padding(.vertical, 26 * u)
    .padding(.horizontal, 32 * u)
    .panelled()
  }
}

private struct LoadingScreen: View {
  let hud: Hud

  var body: some View {
    VStack(spacing: 18 * u) {
      Text("POWERSTAGE").type(64, .heavyItalic)
      if let failure = hud.failure {
        Text(failure).font(.system(size: 24)).multilineTextAlignment(.center)
      } else {
        Color.white.opacity(0.16).frame(width: 420 * u, height: 6 * u)
          .overlay(alignment: .leading) { red.frame(width: 420 * u * hud.progress) }
        Label(text: "Preparing stage")
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      RadialGradient(colors: [Color(red: 0.17, green: 0.25, blue: 0.35), Color(red: 0.04, green: 0.08, blue: 0.13)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 1700)
        .ignoresSafeArea()
    }
  }
}
