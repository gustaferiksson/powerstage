import PowerstageCore
import SwiftUI

struct GarageScreen: View {
  let hud: Hud

  var body: some View {
    if let career = hud.career, let builds = hud.builds {
      HStack(alignment: .bottom, spacing: 14 * u) {
        choices(career)
          .frame(width: 742 * u)
          .padding(.vertical, 24 * u)
          .padding(.horizontal, 28 * u)
          .panelled()
        VStack(alignment: .leading, spacing: 12 * u) {
          Text(builds.next.setup.car.name).type(34)
          Label(text: summary(of: builds.next.spec))
          FigureBars(now: hud.figures[builds.now], next: hud.figures[builds.next]).padding(.vertical, 8 * u)
          Text(advice(career)).type(24, .demiBold).foregroundStyle(muted)
        }
        .frame(width: 520 * u, alignment: .leading)
        .padding(.vertical, 24 * u)
        .padding(.horizontal, 28 * u)
        .panelled()
      }
    }
  }

  private func choices(_ career: Career) -> some View {
    VStack(alignment: .leading, spacing: 18 * u) {
      Purse(title: "Garage", career: career)
      HStack(spacing: 10 * u) { ForEach(CarId.allCases, id: \.self) { carCard($0, career) } }
      HStack(alignment: .top, spacing: 16 * u) {
        ForEach(partColumns, id: \.0) { group, parts in
          VStack(alignment: .leading, spacing: 9 * u) {
            Label(text: group.rawValue)
            ForEach(parts, id: \.self) { partCard($0, career) }
          }
          .frame(maxWidth: .infinity)
        }
      }
      if let part = hud.openPart {
        HStack(spacing: 10 * u) { ForEach(0...Component.maxLevel, id: \.self) { levelCard(part, $0, career) } }
      } else if hud.isPainting {
        HStack(spacing: 10 * u) { ForEach(career.selected.setup.car.liveries, id: \.number) { liveryCard($0, career) } }
      } else {
        HStack(spacing: 10 * u) { ForEach(DamagePart.allCases, id: \.self) { repairCard($0, career) } }
      }
      Legend(rows: [[("A", hud.isPainting ? "Use" : hud.openPart == nil ? "Select" : "Buy or fit"), ("B", "Back")]])
    }
  }

  private func summary(of spec: CarSpec) -> String {
    let wheels = switch spec.drivetrain {
    case .front: "Front-wheel drive"
    case .rear: "Rear-wheel drive"
    case .all: "Four-wheel drive"
    }
    return "\(Int((spec.power / 735.5).rounded())) hp   \(Int(spec.mass)) kg   \(wheels)"
  }

  private func carCard(_ car: CarId, _ career: Career) -> some View {
    let isUsed = career.selected.setup.car == car
    return MenuButton(hud: hud, item: .car(car), color: isUsed ? .white : .white.opacity(0.1)) {
      VStack(alignment: .leading, spacing: 7 * u) {
        Text(car.shortName).type(22)
        Text(isUsed ? "In use" : career.owns(car) ? "Owned" : formatMoney(car.price)).type(19, .demiBold)
      }
      .foregroundStyle(isUsed ? ink : career.owns(car) || career.money >= car.price ? .white : muted)
      .padding(10 * u)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func partCard(_ part: Component, _ career: Career) -> some View {
    let level = career.selected.setup[part]
    let bought = career.boughtLevel(of: part)
    let price = career.price(of: part)
    return MenuButton(hud: hud, item: .component(part), color: .white.opacity(hud.openPart == part ? 0.3 : 0.1)) {
      VStack(alignment: .leading, spacing: 9 * u) {
        Text(part.name(for: career.selected.setup.car)).type(23)
        HStack(spacing: 5 * u) {
          ForEach(0..<Component.maxLevel, id: \.self) { step in
            Color.white.opacity(step < level ? 1 : step < bought ? 0.45 : 0.18).frame(width: 26 * u, height: 8 * u)
          }
          Spacer(minLength: 0)
          Text(price.map(formatMoney) ?? "All bought").type(19, .demiBold).foregroundStyle((price ?? 0) > career.money ? muted : .white)
        }
      }
      .padding(12 * u)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func levelCard(_ part: Component, _ level: Int, _ career: Career) -> some View {
    let bought = career.boughtLevel(of: part)
    let isFitted = career.selected.setup[part] == level
    let price = level == bought + 1 ? career.price(of: part) : nil
    let status = isFitted ? "Fitted" : level <= bought ? "Bought" : price.map(formatMoney) ?? "Locked"
    return MenuButton(hud: hud, item: .level(part, level), color: isFitted ? .white : .white.opacity(0.1)) {
      HStack {
        Text(level == 0 ? "Standard" : "Level \(level)").type(22)
        Spacer(minLength: 0)
        Text(status).type(19, .demiBold)
      }
      .foregroundStyle(isFitted ? ink : level <= bought || (price ?? .max) <= career.money ? .white : muted)
      .padding(12 * u)
      .frame(maxWidth: .infinity)
    }
  }

  private func liveryCard(_ livery: Livery, _ career: Career) -> some View {
    let isUsed = career.selected.livery == livery.number
    let isEarned = career.record(of: career.selected.setup.car).hasEarned(livery.number)
    return MenuButton(hud: hud, item: .livery(livery.number), color: isUsed ? .white : .white.opacity(0.1)) {
      HStack {
        Text(livery.name).type(22)
        Spacer(minLength: 0)
        if !isEarned { Image(systemName: "lock.fill").font(.system(size: 18 * u)) }
      }
      .foregroundStyle(isUsed ? ink : isEarned ? .white : muted)
      .padding(12 * u)
      .frame(maxWidth: .infinity)
    }
  }

  private func repairCard(_ part: DamagePart, _ career: Career) -> some View {
    let cost = career.repairCost(part)
    return MenuButton(hud: hud, item: .repair(part), color: cost > 0 ? red.opacity(0.55) : .white.opacity(0.1)) {
      HStack {
        Text("Repair \(part.rawValue)").type(22, .demiBold)
        Spacer(minLength: 0)
        Text(cost > 0 ? formatMoney(cost) : "Fine").type(22)
      }
      .padding(12 * u)
      .frame(maxWidth: .infinity)
    }
  }

  private func advice(_ career: Career) -> String {
    switch hud.selection {
    case .component(let part): return part.effect(for: career.selected.setup.car, level: career.selected.setup[part] + 1)
    case .level(let part, let level): return part.effect(for: career.selected.setup.car, level: level)
    case .livery(let livery): return career.record(of: career.selected.setup.car).hasEarned(livery) ? "Press A to use this livery." : CarRecord.task(for: livery)
    case .repair: return "Damage makes the car slower until it is repaired."
    case .car(let car):
      if career.selected.setup.car == car { return "The car you drive. Press A to change its livery." }
      if career.owns(car) { return career.progress == nil ? "Press A to use this car." : "You cannot change car during a rally." }
      if career.money < car.price { return "You need \(formatMoney(car.price - career.money)) more." }
      return hud.armed == .car(car) ? "Press A again to buy it." : "Press A to buy."
    default: return " "
    }
  }
}

/// White is what the car in use can do, green what it would gain and red what it would lose.
private struct FigureBars: View {
  let now: CarFigures?
  let next: CarFigures?

  var body: some View {
    VStack(spacing: 11 * u) {
      ForEach(CarFigures.Kind.allCases, id: \.self) { kind in
        let from = now?.share(kind) ?? 0
        let to = next?.share(kind) ?? from
        let isSame = abs(to - from) < 0.008
        HStack(spacing: 14 * u) {
          Text(kind.name).type(22, .demiBold).frame(width: 160 * u, alignment: .leading)
          GeometryReader { area in
            ZStack(alignment: .leading) {
              Color.white.opacity(0.14)
              (to > from ? green : red).frame(width: area.size.width * max(from, to))
              Color.white.frame(width: area.size.width * min(from, to))
            }
          }
          .frame(height: 12 * u)
          .clipShape(.rect(cornerRadius: 2 * u))
          Text((next ?? now).map { kind.text($0) } ?? "").type(22).foregroundStyle(isSame ? .white : to > from ? green : loss).frame(width: 100 * u, alignment: .trailing)
        }
      }
    }
    .animation(.easeOut(duration: 0.18), value: next)
  }
}

private let loss = Color(red: 1, green: 0.42, blue: 0.42)

extension CarFigures.Kind {
  fileprivate var name: String {
    switch self {
    case .acceleration: "0 to 100 km/h"
    case .exit: "Out of corners"
    case .topSpeed: "Top speed"
    case .braking: "Braking"
    case .tarmacGrip: "Tarmac grip"
    case .snowGrip: "Snow grip"
    case .turning: "Turn-in"
    case .calm: "Stability"
    }
  }

  fileprivate func text(_ figures: CarFigures) -> String {
    switch self {
    case .acceleration: String(format: "%.1f s", figures[self])
    case .topSpeed: "\(Int(figures[self].rounded())) km/h"
    case .braking: "\(Int(figures[self].rounded())) m"
    default: "\(Int((figures.share(self) * 100).rounded()))"
    }
  }
}
