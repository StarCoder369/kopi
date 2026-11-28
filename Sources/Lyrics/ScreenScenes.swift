import SwiftUI
import LyricsCore

/// Lines arrive as stacked notifications under a large clock.
struct NotificationsView: View {
    var input: SceneInput
    var title: String

    var body: some View {
        GeometryReader { space in
            let unit = min(space.size.width, space.size.height * 1.6) * 0.022
            let lines = input.timeline.visible(at: input.time + Pop.lead, limit: 4)
            VStack(spacing: unit * 0.55) {
                if !lines.isEmpty {
                    Text(Date.now, format: .dateTime.hour().minute())
                        .font(.system(size: unit * 6, weight: .semibold, design: .rounded))
                        .shadow(color: .black.opacity(0.4), radius: 8)
                        .padding(.bottom, unit)
                }
                // Newest on top; older ones tuck in behind.
                ForEach(Array(lines.reversed().enumerated()), id: \.element.id) { age, bubble in
                    card(bubble, age: age, unit: unit)
                }
            }
            .frame(width: unit * 30)
            .frame(width: space.size.width, height: space.size.height, alignment: .center)
            .animation(.spring(response: 0.45, dampingFraction: 0.75), value: lines.last?.id)
        }
    }

    private func card(_ bubble: Bubble, age: Int, unit: Double) -> some View {
        let landed = Bounce.arrival(input.time - bubble.line.start + Pop.lead, punch: input.punch)
        let playing = input.effectsOn ? input.timeline.effect(for: bubble, at: input.time) : nil
        return HStack(alignment: .top, spacing: unit * 0.8) {
            RoundedRectangle(cornerRadius: unit * 0.6, style: .continuous)
                .fill(input.accent.gradient)
                .frame(width: unit * 2.8, height: unit * 2.8)
                .overlay(Image(systemName: bubble.line.words.compactMap { WordIcon.symbol(for: $0.text) }.first ?? "music.note")
                    .font(.system(size: unit * 1.4, weight: .semibold)).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: unit * 0.15) {
                HStack {
                    Text(title).font(.system(size: unit * 0.95, weight: .semibold)).lineLimit(1)
                    Spacer()
                    Text(age == 0 ? "now" : "\(Int(max(1, input.time - bubble.line.start)))s ago")
                        .font(.system(size: unit * 0.85)).opacity(0.55)
                }
                LineWords(words: bubble.line.words, time: LineWords.settled(input.time, words: bubble.line.words),
                          color: .white, unit: unit * 1.25, weight: .regular, font: Style.font,
                          animated: true, punch: input.punch)
            }
        }
        .foregroundStyle(.white)
        .padding(unit * 0.9)
        .background(Color(white: 0.12).opacity(0.86), in: RoundedRectangle(cornerRadius: unit * 1.5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: unit * 1.5, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .modifier(EffectLook(effect: playing?.effect, elapsed: playing?.elapsed ?? 0, punch: input.punch, unit: unit * 1.2))
        .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
        .scaleEffect((1 - 0.05 * Double(age)) * (age == 0 ? 0.7 + 0.3 * landed + 0.02 * input.beat * input.punch : 1))
        .offset(y: age == 0 ? (1 - landed) * -unit * 3 : 0)
        .opacity(1 - 0.2 * Double(age))
        .zIndex(Double(-age))
    }
}

/// The song as a run of payments, one card for every line. Our own design, not any wallet's.
struct PayDayView: View {
    var input: SceneInput
    var artist: String

    var body: some View {
        GeometryReader { space in
            let unit = min(space.size.width, space.size.height * 1.6) * 0.022
            let lines = input.timeline.visible(at: input.time + Pop.lead, limit: 3)
            VStack(spacing: unit * 0.8) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, bubble in
                    card(bubble, current: index == lines.count - 1, unit: unit)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
            .animation(.spring(response: 0.5, dampingFraction: 0.72), value: lines.last?.id)
        }
    }

    private func card(_ bubble: Bubble, current: Bool, unit: Double) -> some View {
        let age = input.time - bubble.line.start + Pop.lead
        let landed = Bounce.arrival(age, punch: input.punch)
        // One unit of play money for every word sung so far.
        let total = bubble.line.words.filter { input.time + Pop.lead >= $0.start }.count
        let sent = !bubble.isReply
        let playing = input.effectsOn ? input.timeline.effect(for: bubble, at: input.time) : nil
        return VStack(alignment: .leading, spacing: unit * 0.4) {
            HStack {
                Text(sent ? "You paid \(artist)" : "\(artist) paid you").lineLimit(1)
                Spacer()
                Image(systemName: sent ? "arrow.up.right.circle.fill" : "arrow.down.left.circle.fill")
            }
            .font(.system(size: unit * 0.95, weight: .semibold)).opacity(0.75)
            Text("♪\(total).00")
                .font(.system(size: unit * (current ? 4.6 : 2.4), weight: .bold, design: .rounded))
                .contentTransition(.numericText())
            LineWords(words: bubble.line.words, time: LineWords.settled(input.time, words: bubble.line.words),
                      color: .white, unit: unit * 1.25, weight: .medium, font: Style.font,
                      animated: true, punch: input.punch)
        }
        .foregroundStyle(.white)
        .padding(unit * 1.4)
        .frame(width: unit * (current ? 25 : 21), alignment: .leading)
        .background(LinearGradient(colors: sent ? [Color(red: 0.05, green: 0.42, blue: 0.26), Color(red: 0.01, green: 0.16, blue: 0.11)]
                                       : [Color(white: 0.24), Color(white: 0.07)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: unit * 1.7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: unit * 1.7, style: .continuous)
            .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)))
        .modifier(EffectLook(effect: playing?.effect, elapsed: playing?.elapsed ?? 0, punch: input.punch, unit: unit * 1.3))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 10)
        .rotation3DEffect(.degrees(current ? (1 - landed) * 70 * input.punch : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
        .scaleEffect(current ? 0.8 + 0.2 * landed + 0.02 * input.beat * input.punch : 1)
        .opacity(current ? 1 : 0.7)
    }
}

/// A walk across a whole map: the dot moves on the beat and each line drops a pin.
struct MapWalkView: View {
    var input: SceneInput
    var maps: [String: MapScene]
    var tempo: Double?

    var body: some View {
        GeometryReader { space in
            let unit = min(space.size.width, space.size.height * 1.6) * 0.022
            let lines = input.timeline.visible(at: input.time + Pop.lead, limit: 1)
            // Only a place whose map is ready, so the label always matches the picture.
            let places = input.timeline.bubbles.compactMap(\.place) + [Places.opening].compactMap { $0 }
            if let bubble = lines.last, let place = places.first(where: { maps[$0.name] != nil }),
               let scene = maps[place.name], let last = bubble.line.words.last {
                // The walk starts over every few lines.
                let first = input.timeline.bubbles[(bubble.id / 6) * 6]
                let following = input.timeline.bubbles.dropFirst(first.id + 6).first?.line.start
                let end = following ?? (input.timeline.bubbles.last?.line.start ?? first.line.start) + 4
                let steps = input.timeline.bubbles.dropFirst(first.id).prefix(6).map(\.line.start)
                let journey = Journey(start: first.line.start, duration: max(3, end - first.line.start), steps: steps)
                let width = min(space.size.width * 0.82, space.size.height * 1.35)
                VStack(spacing: 0) {
                    MovingMap(scene: scene, journey: journey, time: input.time, punch: input.punch)
                        .rotation3DEffect(.degrees(18), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                        .scaleEffect(1.14)
                        .frame(width: width, height: width * 0.5)
                        .clipped()
                    VStack(alignment: .leading, spacing: unit * 0.3) {
                        LineWords(words: bubble.line.words, time: LineWords.settled(input.time, words: bubble.line.words),
                                  color: .white, unit: unit * 1.5, weight: .bold, font: Style.font,
                                  animated: true, punch: input.punch)
                        Label("\(place.name) · stop \(bubble.id % 6 + 1)", systemImage: "location.fill")
                            .font(.system(size: unit * 0.8)).foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(unit)
                    .frame(width: width, alignment: .leading)
                    .background(Color(red: 0.13, green: 0.13, blue: 0.15))
                }
                .clipShape(RoundedRectangle(cornerRadius: unit * 1.6, style: .continuous))
                .shadow(color: .black.opacity(0.5), radius: 28, y: 18)
                .frame(width: space.size.width, height: space.size.height)
                .opacity(input.presence(after: last))
            }
        }
    }
}
