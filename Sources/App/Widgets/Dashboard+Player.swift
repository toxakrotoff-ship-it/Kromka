import SwiftUI

extension Dashboard {
    private func mediaButton(_ symbol: String, _ title: String, key: MediaKey) -> some View {
        let main = key == .play
        return Button {
            m.send(key)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: main ? 15 : 14, weight: .semibold))
                .foregroundStyle(main ? Color.black : Color.white)
                .offset(x: symbol == "play.fill" ? 1 : 0)
                .frame(width: 34, height: 34)
                .background(main ? mint : Color.clear, in: Circle())
        }
        .clipShape(Circle()).contentShape(Circle()).help(title).accessibilityLabel(title)
    }

    var playerWidget: some View {
        let scale = m.board.size(.player)
        let state = m.playback
        let info = m.media
        let source = info.flatMap { m.playerPath($0.bundle) }
        let active = info?.playing ?? !state.playing.isEmpty
        let fallback = m.players.first { state.playing.contains($0) } ?? m.players.first { state.output.contains($0) }
        let path = info == nil ? fallback : source
        let name = path.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
        let video = path.map { state.video.contains($0) } ?? false
        let status: String
        if info?.playing == false {
            status = tr("Пауза")
        } else if video {
            status = tr("Видео")
        } else {
            status = active ? tr("Играет") : tr("Аудиовыход")
        }
        let details = [name, info?.artist, name == nil && info == nil ? nil : status].compactMap { $0 }.filter {
            !$0.isEmpty
        }.joined(separator: "  ·  ")
        let accent = active ? mint : mint.opacity(0.75)
        let art = info?.art
        let change = animate && m.fx.dissolve
        let artworkID = art?.key ?? 0
        return VStack(alignment: .leading, spacing: 7) {
            if info != nil || !details.isEmpty {
                HStack(spacing: 10) {
                    if scale != .small, m.fx.cover, let art {
                        art.cover.scaledToFill().frame(
                            width: video ? scale.pick(0, 82, 106) : scale.pick(0, 58, 82), height: scale.pick(0, 58, 82)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.18)))
                        .id(art.key).transition(.opacity)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        if let info, !info.title.isEmpty {
                            TrackTitle(value: info.title, marquee: animate && m.fx.marquee)
                                .id(info.identity).transition(.opacity)
                        }
                        if !details.isEmpty {
                            HStack(spacing: 5) {
                                if animate && active && m.fx.equalizer {
                                    Equalizer(tint: accent)
                                } else {
                                    Image(systemName: video ? "play.rectangle.fill" : "waveform")
                                }
                                Text(verbatim: details).lineLimit(1).truncationMode(.middle)
                            }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(accent).help(details)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.animation(change ? .easeInOut(duration: 0.3) : nil, value: info?.identity)
                    .animation(change ? .easeInOut(duration: 0.3) : nil, value: artworkID)
            }
            if let info, info.position != nil || info.duration != nil {
                TimeBar(info: info, color: accent, enabled: m.fx.seek && info.canSeek) { m.seek(info, fraction: $0) }
            }
            HStack(spacing: 4) {
                ForEach(m.players, id: \.self) { player in
                    let title = URL(fileURLWithPath: player).deletingPathExtension().lastPathComponent
                    Button {
                        m.open(player)
                    } label: {
                        badge(player, size: 35)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(player == path ? accent : .clear, lineWidth: 1.4)
                            }
                    }.help(title).accessibilityLabel(title)
                }
                Spacer(minLength: 3)
                mediaButton("backward.end.fill", tr("Предыдущий трек"), key: .previous)
                mediaButton(
                    active ? "pause.fill" : "play.fill", active ? tr("Пауза") : tr("Воспроизвести или приостановить"),
                    key: .play)
                mediaButton("forward.end.fill", tr("Следующий трек"), key: .next)
            }
        }.padding(.horizontal, 13).padding(.vertical, scale.pick(6, 11, 16))
            .background {
                ZStack {
                    if m.fx.blur, let art {
                        GeometryReader { g in
                            Image(decorative: art.backdrop, scale: 1).resizable().interpolation(.high).frame(
                                width: g.size.width, height: g.size.height
                            )
                            .blur(radius: 26, opaque: true).overlay(.black.opacity(0.70))
                            .id(art.key).transition(.opacity)
                        }
                    }
                    LinearGradient(
                        colors: [Color.lilac.opacity(0.17), .white.opacity(0.06), mint.opacity(0.115)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                }.clipShape(RoundedRectangle(cornerRadius: 17))
                    .animation(change ? .easeInOut(duration: 0.3) : nil, value: artworkID)
            }
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Self.glint, lineWidth: 0.8))
    }
}
