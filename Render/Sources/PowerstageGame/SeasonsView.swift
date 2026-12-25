import PowerstageCore
import SwiftUI

struct SeasonsScreen: View {
  let hud: Hud

  var body: some View {
    if let career = hud.career {
      VStack(alignment: .leading, spacing: 18 * u) {
        Purse(title: "Seasons", career: career)
        HStack(alignment: .top, spacing: 14 * u) {
          ForEach(Season.all, id: \.number) { season in column(season, career).frame(width: 330 * u) }
        }
        details(career).frame(height: 96 * u, alignment: .topLeading)
        Legend(rows: [[("A", "Select"), ("B", "Back")]])
      }
      .fixedSize(horizontal: true, vertical: false)
      .padding(.vertical, 26 * u)
      .padding(.horizontal, 32 * u)
      .panelled()
    }
  }

  private func column(_ season: Season, _ career: Career) -> some View {
    let isOpen = season.number <= career.unlockedSeasons.count
    return VStack(spacing: 12 * u) {
      MenuButton(hud: hud, item: .season(season.number), color: season.number == career.season.number ? red : grey) {
        VStack(alignment: .leading, spacing: 5 * u) {
          Text(season.name).type(28)
          Text(isOpen ? status(season, career) : "Locked").type(20, .demiBold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14 * u)
      }
      ForEach(season.rallies.indices, id: \.self) { index in
        MenuButton(hud: hud, item: .again(rally: index, season: season.number), color: .white.opacity(0.1)) { card(season, index, career) }
      }
    }
    .opacity(isOpen ? 1 : 0.4)
  }

  private func status(_ season: Season, _ career: Career) -> String {
    guard let driven = career.driven(in: season.number) else { return "Start" }
    return driven == season.rallies.count ? "Finished, start again" : "Rally \(driven + 1) of \(season.rallies.count) is next"
  }

  private func card(_ season: Season, _ index: Int, _ career: Career) -> some View {
    let result = career.result(of: season.rallies[index])
    return HStack {
      VStack(alignment: .leading, spacing: 5 * u) {
        Text(season.rallies[index].name).type(23)
        Text(result.map { formatTime($0.total) } ?? (career.isDone(index, in: season.number) ? "No time saved" : "Not driven")).type(20, .demiBold).foregroundStyle(muted)
      }
      Spacer(minLength: 0)
      if let result { Text("\(result.position)").type(40).foregroundStyle(result.position == 1 ? green : .white) }
    }
    .frame(height: 56 * u)
    .padding(.vertical, 8 * u)
    .padding(.horizontal, 14 * u)
  }

  @ViewBuilder private func details(_ career: Career) -> some View {
    switch hud.selection {
    case .again(let index, let number):
      let rally = Season.all[number - 1].rallies[index]
      VStack(alignment: .leading, spacing: 10 * u) {
        if let result = career.result(of: rally), result.times.count == rally.courses.count {
          HStack(spacing: 28 * u) {
            ForEach(rally.courses.indices, id: \.self) { stage in
              VStack(alignment: .leading, spacing: 4 * u) {
                Text(rally.courses[stage].title).type(20, .demiBold).foregroundStyle(muted)
                Text(formatTime(result.times[stage])).type(24)
              }
            }
          }
        }
        Text(career.isDone(index, in: number) ? "Press A to drive it again. A better place pays the difference in prize money." : "Finish the rallies before it to get here.").type(22, .demiBold)
      }
    case .season: Text("Every season keeps its place when you go to another.").type(22, .demiBold)
    default: EmptyView()
    }
  }
}
