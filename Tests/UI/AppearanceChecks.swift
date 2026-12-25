import AppKit

extension App {
    func verifyClock() {
        precondition(model.settings == .clock && model.busy && !model.stream.running)
        model.appearance.clock = ClockStyle(
            twelve: true, seconds: true, size: .large, face: .mono,
            ink: .sky, dateLook: .full, side: .right)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
            capture("clock")
            model.fx.digits = false
            clickHeader(x: 300, fromTop: 296)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
                precondition(model.appearance.clock.face == .dot)
                precondition(Appearance.load(model.defaults).clock == model.appearance.clock)
                capture("dot")
                model.appearance.clock.twelve = false
                model.appearance.clock.seconds = false
                model.appearance.clock.side = .below
                model.appearance.clock.ink = .mint
                verifyDot()
            }
        }
    }

    private func verifyDot() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
            capture("dot24")
            print("PASS DOT click, saved font, 12h with seconds and 24h without seconds")
            verifyFaces(0)
        }
    }

    private func verifyFaces(_ i: Int) {
        let faces: [ClockFace] = [.led, .pixel, .retro, .outline]
        if i == faces.count {
            model.appearance.clock.face = .dot
            model.appearance.clock.dateStyle = DateOptions(face: .dot, size: .regular, ink: .mint, match: true)
            model.appearance.clock.side = .right
            model.appearance.clock.seconds = false
            model.settings = .date
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                capture("date")
                precondition(Appearance.load(model.defaults).clock == model.appearance.clock)
                print("PASS clock and date styles persisted")
                model.appearance.clock.resetDate()
                model.appearance.clock.side = .below
                verifyOtherSettings()
            }
            return
        }
        let face = faces[i]
        model.appearance.clock = ClockStyle(
            twelve: true, seconds: true, size: .large, face: face,
            ink: [.gold, .mint, .peach, .sky][i], dateLook: .full, side: .right)
        model.appearance.clock.dateStyle = DateOptions(
            face: DateFace.allCases[i], size: .large, ink: .white, match: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
            capture("face" + String(i))
            verifyFaces(i + 1)
        }
    }

    private func verifyOtherSettings() {
        model.appearance.clock.twelve = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            model.fx.digits = true
            model.appearance.clock.seconds = true
            model.appearance.clock.face = .rounded
            model.appearance.clock.side = .below
            model.appearance.clock.ink = .violet
            model.appearance.panel.accent = .violet
            model.appearance.panel.glass = .light
            model.appearance.panel.toggle(.player)
            model.appearance.panel.toggle(.calendar)
            model.settings = .panel
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) { [self] in
                capture("panel-en")
                model.language = .ru
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
                    capture("panel")
                    precondition(statusMenu().item(withTitle: "Язык") != nil)
                    checkEffects()
                }
            }
        }
    }

    private func checkEffects() {
        model.settings = .effects
        model.fx.theme = .midnight
        model.fx.chart = .rings
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [self] in
            capture("effects")
            clickHeader(x: 140, fromTop: 212)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                capture("motion")
                clickHeader(x: panel.frame.width - 48)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                    precondition(model.settings == nil)
                    verifyPreferences()
                }
            }
        }
    }

    private func verifyPreferences() {
        let saved = Model(defaults: model.defaults)
        precondition(saved.language == .ru && saved.fx == model.fx)
        capture("rings")
        precondition(saved.appearance == model.appearance && saved.shelf == model.shelf)
        precondition(!saved.shows(.player) && !saved.shows(.calendar))
        precondition(!model.stream.running)
        model.appearance.panel.hidden = Set(SectionID.allCases)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            capture("minimal")
            precondition(panel.frame.height < 180)
            clickHeader()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [self] in
                precondition(model.settings == .clock)
                finishChecks(saved: saved.shelf)
            }
        }
    }
}
