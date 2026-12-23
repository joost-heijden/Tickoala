import Foundation
import TickoalaCore

func timerChecks() {
    suite("Timer logic") {
        test("a start event begins a block on the active project") {
            let fixture = try Fixture()
            let project = try fixture.project(fixture.profileA)

            let outcome = try fixture.event("Office A", .start, "2026-09-10 09:00")

            expect(outcome.isStarted, "expected a started block, got \(outcome)")
            let running = try expectNotNil(try fixture.store.runningEntry(profileId: fixture.profileA.id))
            expectEqual(running.projectId, project.id, "block project")
            expectEqual(running.startedAt, at("2026-09-10 09:00"), "start time")
            expectEqual(running.source, .controlplane, "source")
        }

        test("without a chosen project the tracker does not start automatically") {
            let fixture = try Fixture()

            let outcome = try fixture.event("Office A", .start, "2026-09-10 09:00")

            expectEqual(outcome, .needsProject(profileId: fixture.profileA.id))
            expect(try fixture.store.runningEntry(profileId: fixture.profileA.id) == nil, "no timer may be running")
            expect(try fixture.store.state(profileId: fixture.profileA.id).attention != nil, "the user must get a notice")
        }

        test("the first start of the day asks which project to work on") {
            let fixture = try Fixture()
            let first = try fixture.project(fixture.profileA)
            let second = try fixture.store.createProject(
                profileId: fixture.profileA.id, number: "2402", name: "Support"
            )
            try fixture.store.setSetting(key: "project-prompt", value: ProjectPrompt.firstOfDay.rawValue)

            let outcome = try fixture.event("Office A", .start, "2026-09-10 09:00")

            expectEqual(outcome, .needsProjectChoice(profileId: fixture.profileA.id, projectIds: [first.id, second.id]))
            expect(try fixture.store.runningEntry(profileId: fixture.profileA.id) == nil, "no block until a project is chosen")
        }

        test("an earlier block that day counts as the first start") {
            let fixture = try Fixture()
            let active = try fixture.project(fixture.profileA)
            _ = try fixture.store.createProject(profileId: fixture.profileA.id, number: "2402", name: "Support")
            try fixture.store.setSetting(key: "project-prompt", value: ProjectPrompt.firstOfDay.rawValue)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: active.id,
                startedAt: at("2026-09-10 08:00"), endedAt: at("2026-09-10 09:00"),
                status: .completed, source: .manual, note: nil
            )

            let outcome = try fixture.event("Office A", .start, "2026-09-10 10:00")

            expect(outcome.isStarted, "the question is already answered, so it starts directly, got \(outcome)")
        }

        test("the every-arrival question fires again after an earlier block") {
            let fixture = try Fixture()
            let active = try fixture.project(fixture.profileA)
            _ = try fixture.store.createProject(profileId: fixture.profileA.id, number: "2402", name: "Support")
            try fixture.store.setSetting(key: "project-prompt", value: ProjectPrompt.everyArrival.rawValue)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: active.id,
                startedAt: at("2026-09-10 08:00"), endedAt: at("2026-09-10 09:00"),
                status: .completed, source: .manual, note: nil
            )

            let outcome = try fixture.event("Office A", .start, "2026-09-10 10:00")

            guard case .needsProjectChoice = outcome else {
                expect(false, "expected a project choice, got \(outcome)")
                return
            }
        }

        test("a second start does not make a second block") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)

            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")
            // Well outside the dedupe window, so this event is really evaluated.
            let second = try fixture.event("Office A", .start, "2026-09-10 10:00")

            expectEqual(second, .alreadyRunning(entryId: 1))
            expectEqual(try fixture.entries().count, 1, "number of blocks")
        }

        test("repeated events within the time window are ignored") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)

            _ = try fixture.event("Office A", .start, "2026-09-10 09:00:00")
            let repeated = try fixture.event("Office A", .start, "2026-09-10 09:00:20")

            expectEqual(repeated, .ignoredDuplicate)
            expectEqual(try fixture.store.recentEvents().count, 1, "number of logged events")
        }

        test("a repeat just across the bucket boundary also counts as a repeat") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            try fixture.store.setSetting(key: "dedupe-window-seconds", value: 30)

            // 09:00:29 and 09:00:31 fall in different 30-second buckets.
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00:29")
            let repeated = try fixture.event("Office A", .start, "2026-09-10 09:00:31")

            expectEqual(repeated, .ignoredDuplicate)
        }

        test("an unknown Wi-Fi context does nothing automatically") {
            let fixture = try Fixture()

            let outcome = try fixture.event("Café", .start, "2026-09-10 09:00")

            expectEqual(outcome, .ignoredUnknownContext)
            expect(try fixture.store.runningEntries().isEmpty, "no timer may be running")
            expectEqual(try fixture.store.recentEvents().count, 1, "an ignored event is logged too")
        }

        test("an inactive profile does not react to its context") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            try fixture.store.updateProfile(id: fixture.profileA.id, active: false)

            expectEqual(try fixture.event("Office A", .start, "2026-09-10 09:00"), .ignoredInactiveProfile)
            expect(try fixture.store.runningEntries().isEmpty, "no timer may be running")
        }

        test("a same-day stop keeps the block running until the workday end") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            let outcome = try fixture.event("Office A", .stop, "2026-09-10 17:00")
            expectEqual(outcome, .stopScheduled(effectiveAt: at("2026-09-10 18:00")))
            expect(try fixture.store.runningEntry(profileId: fixture.profileA.id) != nil, "the block keeps running during the day")

            let before = try fixture.tracker.finalizePendingStops(now: at("2026-09-10 17:59"))
            expect(before.isEmpty, "before the workday end nothing closes yet")
            expect(try fixture.store.runningEntry(profileId: fixture.profileA.id) != nil, "the timer is still running")

            let closed = try fixture.tracker.finalizePendingStops(now: at("2026-09-10 18:01"))
            expectEqual(closed.count, 1, "the workday end is over, the block closes")
            let entry = try expectNotNil(try fixture.store.entry(id: 1))
            expectEqual(entry.status, .completed)
            expectEqual(entry.endedAt, at("2026-09-10 17:00"), "the end is the moment of the stop signal")
            expectEqual(entry.duration(), 8 * 3600, "duration in seconds")
        }

        test("a block without a signal is closed at the previous workday end") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            // The Mac slept: no stop signal ever arrived, the next tick is the morning after.
            try fixture.tracker.tick(now: at("2026-09-11 08:00"))

            let entry = try expectNotNil(try fixture.store.entry(id: 1))
            expectEqual(entry.status, .completed, "the block does not run into the next day")
            expectEqual(entry.endedAt, at("2026-09-10 18:00"), "it ends at the workday end")
            expectEqual(entry.duration(), 9 * 3600)
        }

        test("the workday end is configurable") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            try fixture.store.setSetting(key: "workday-end-minutes", value: 17 * 60)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            let outcome = try fixture.event("Office A", .stop, "2026-09-10 12:00")
            expectEqual(outcome, .stopScheduled(effectiveAt: at("2026-09-10 17:00")))
        }

        test("a check-in near the workday start snaps to the start") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            // Start is 08:00 by default; checking in at 08:07 or 08:25 counts from 08:00.
            _ = try fixture.event("Office A", .start, "2026-09-10 08:07")

            let entry = try expectNotNil(try fixture.store.runningEntry(profileId: fixture.profileA.id))
            expectEqual(entry.startedAt, at("2026-09-10 08:00"))
        }

        test("a check-in within half an hour after the start still snaps to the start") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 08:25")

            let entry = try expectNotNil(try fixture.store.runningEntry(profileId: fixture.profileA.id))
            expectEqual(entry.startedAt, at("2026-09-10 08:00"))
        }

        test("a check-in further out rounds to the nearest half hour") {
            let early = try Fixture()
            try early.project(early.profileA)
            _ = try early.event("Office A", .start, "2026-09-10 08:40")
            expectEqual(try early.store.runningEntry(profileId: early.profileA.id)?.startedAt, at("2026-09-10 08:30"))

            let late = try Fixture()
            try late.project(late.profileA)
            _ = try late.event("Office A", .start, "2026-09-10 08:50")
            expectEqual(try late.store.runningEntry(profileId: late.profileA.id)?.startedAt, at("2026-09-10 09:00"))
        }

        test("a departure rounds to the nearest half hour") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            _ = try fixture.tracker.handle(
                ContextEvent(context: "Office A", kind: .stop, at: at("2026-09-10 16:52")),
                now: at("2026-09-11 08:00")
            )

            let entry = try expectNotNil(try fixture.store.entry(id: 1))
            expectEqual(entry.endedAt, at("2026-09-10 17:00"))
        }

        test("a brief Wi-Fi dropout does not close the block") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            _ = try fixture.event("Office A", .stop, "2026-09-10 11:00")
            let back = try fixture.event("Office A", .start, "2026-09-10 11:00:40")

            expectEqual(back, .stopCancelled(entryId: 1))
            try fixture.tracker.tick(now: at("2026-09-10 11:05"))
            let entry = try expectNotNil(try fixture.store.entry(id: 1))
            expectEqual(entry.status, .running, "the block keeps running")
            expect(entry.endedAt == nil, "no end was recorded")
            expectEqual(try fixture.entries().count, 1, "no second block")
        }

        test("a long dropout during the day still keeps one block") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")
            _ = try fixture.event("Office A", .stop, "2026-09-10 12:00")

            // Well past any old grace period: the block still continues.
            let back = try fixture.event("Office A", .start, "2026-09-10 14:00")

            expectEqual(back, .stopCancelled(entryId: 1))
            expectEqual(try fixture.entries().count, 1, "one block for the whole day")
        }

        test("starting another customer closes the block that was left") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA, number: "2401")
            try fixture.project(fixture.profileB, number: "B-1")
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")
            _ = try fixture.event("Office A", .stop, "2026-09-10 12:00")

            let outcome = try fixture.event("Office B", .start, "2026-09-10 12:30")

            expect(outcome.isStarted, "the new customer starts instead of a conflict")
            let left = try expectNotNil(try fixture.store.entry(id: 1))
            expectEqual(left.status, .completed)
            expectEqual(left.endedAt, at("2026-09-10 12:00"), "closed at the stop signal, not at the new start")
            expectEqual(try fixture.entries().count, 2, "one block per customer")
        }

        test("a stop whose day has passed becomes final immediately") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            let outcome = try fixture.tracker.handle(
                ContextEvent(context: "Office A", kind: .stop, at: at("2026-09-10 17:00")),
                now: at("2026-09-11 08:00")
            )

            expectEqual(outcome, .stopped(entryId: 1))
            let entry = try expectNotNil(try fixture.store.entry(id: 1))
            expectEqual(entry.endedAt, at("2026-09-10 17:00"))
        }

        test("leaving without a running timer only produces a log line") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)

            let outcome = try fixture.event("Office A", .stop, "2026-09-10 17:00")

            expectEqual(outcome, .noRunningTimer)
            expect(try fixture.entries().isEmpty, "no empty block appears")
            expectEqual(try fixture.store.recentEvents().count, 1, "the departure is logged though")
        }

        test("two work contexts at once stop nothing and ask for a choice") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA, number: "2401")
            try fixture.project(fixture.profileB, number: "B-1")
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            let outcome = try fixture.event("Office B", .start, "2026-09-10 09:30")

            expectEqual(outcome, .conflict(runningProfileId: fixture.profileA.id))
            expect(try fixture.store.runningEntry(profileId: fixture.profileA.id) != nil, "the first block keeps running")
            expect(try fixture.store.runningEntry(profileId: fixture.profileB.id) == nil, "the second profile does not start")
            expectEqual(try fixture.tracker.status(now: at("2026-09-10 09:30")).mode, .attention)
        }

        test("pausing closes the block, resuming starts a new block") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            _ = try fixture.tracker.pause(profileId: fixture.profileA.id, now: at("2026-09-10 12:00"))
            expectEqual(try fixture.tracker.status(now: at("2026-09-10 12:15")).mode, .paused)

            _ = try fixture.tracker.resume(profileId: fixture.profileA.id, now: at("2026-09-10 12:30"))
            _ = try fixture.tracker.stop(profileId: fixture.profileA.id, now: at("2026-09-10 17:00"))

            let entries = try fixture.entries()
            expectEqual(entries.count, 2, "pausing splits the day into two blocks")
            expectEqual(entries.first?.duration(), 3 * 3600, "morning block")
            expectEqual(entries.last?.duration(), 4.5 * 3600, "afternoon block")
            expect(entries.allSatisfy { $0.status == .completed }, "both blocks are completed")
        }

        test("during a manual pause a context event starts nothing") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")
            _ = try fixture.tracker.pause(profileId: fixture.profileA.id, now: at("2026-09-10 12:00"))

            let outcome = try fixture.event("Office A", .start, "2026-09-10 12:10")

            expectEqual(outcome, .pausedManually)
            expect(try fixture.store.runningEntry(profileId: fixture.profileA.id) == nil, "the pause stays in place")
        }

        test("a block that runs too long becomes 'open' and asks for correction") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            // Same day, so the workday-end rule does not touch it; the block is
            // simply implausible (over sixteen hours) and needs a manual end.
            _ = try fixture.event("Office A", .start, "2026-09-10 07:00")

            try fixture.tracker.tick(now: at("2026-09-10 23:30"))

            let entry = try expectNotNil(try fixture.store.entry(id: 1))
            expectEqual(entry.status, .open, "status after a block that ran too long")
            expect(entry.endedAt == nil, "no end is invented")
            expectEqual(try fixture.tracker.status(now: at("2026-09-10 23:30")).mode, .attention)
        }

        test("the menu bar shows the elapsed time of the running block") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA, number: "2401", name: "Migration")
            _ = try fixture.event("Office A", .start, "2026-09-10 09:00")

            let status = try fixture.tracker.status(now: at("2026-09-10 10:35"))

            expectEqual(status.mode, .working)
            expectEqual(status.menuBarTitle, "1:35")
            expectEqual(status.primary?.project?.label, "2401 — Migration")
        }

        test("the month revenue counts the running block at the customer's rate") {
            let fixture = try Fixture()
            let profile = try fixture.store.createProfile(
                name: "Organization C", contexts: ["Office C"], hourlyRateCents: 10_000
            )
            try fixture.project(profile)
            _ = try fixture.event("Office C", .start, "2026-09-10 09:00")

            let status = try fixture.tracker.status(now: at("2026-09-10 10:35"))
            let item = try expectNotNil(status.profiles.first { $0.profile.id == profile.id })

            expectEqual(item.monthTotal, 95 * 60, "net hours this month")
            expectEqual(item.monthAmountCents, 15_833, "amount at 100 euro per hour")
        }
    }
}

func timerSwitchChecks() {
    suite("Switching timers") {
        test("starting another client closes the running block at the same moment") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            try fixture.project(fixture.profileB, number: "2501", name: "Research")

            _ = try fixture.tracker.start(profileId: fixture.profileA.id, now: at("2026-12-23 09:00"))
            let started = try fixture.tracker.start(profileId: fixture.profileB.id, now: at("2026-12-23 10:15"))

            let running = try fixture.store.runningEntries()
            expectEqual(running.count, 1, "only one timer runs")
            expectEqual(running.first?.profileId, fixture.profileB.id)
            expect(try fixture.store.runningEntry(profileId: fixture.profileA.id) == nil, "the first client's block is closed")
            let closed = try expectNotNil(try fixture.store.entries(from: at("2026-12-23 00:00"), to: at("2026-12-24 00:00"), profileId: fixture.profileA.id).first)
            expectEqual(closed.endedAt, at("2026-12-23 10:15"), "the old block ends where the new one starts")
            expectEqual(closed.status, .completed)
            expectEqual(started.startedAt, at("2026-12-23 10:15"))
        }

        test("starting another client clears the previous client's paused state") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            try fixture.project(fixture.profileB, number: "2501", name: "Research")
            _ = try fixture.tracker.start(profileId: fixture.profileA.id, now: at("2026-12-23 09:00"))
            _ = try fixture.tracker.pause(profileId: fixture.profileA.id, now: at("2026-12-23 09:30"))
            expect(try fixture.store.state(profileId: fixture.profileA.id).paused, "A is paused")
            _ = try fixture.tracker.start(profileId: fixture.profileB.id, now: at("2026-12-23 10:00"))
            expect(!(try fixture.store.state(profileId: fixture.profileA.id).paused), "A is no longer paused")
        }

        test("an automatic arrival on another project closes the previous running block") {
            let fixture = try Fixture()
            try fixture.project(fixture.profileA)
            try fixture.project(fixture.profileB, number: "2501", name: "Research")
            _ = try fixture.event("Office A", .start, "2026-12-23 09:00")
            _ = try fixture.event("Office A", .stop, "2026-12-23 10:00")
            // A forced switch at the same event time leaves only one block running.
            let atTime = at("2026-12-23 10:00")
            try fixture.tracker.cancelPendingStop(profileId: fixture.profileA.id)
            _ = try fixture.tracker.start(profileId: fixture.profileB.id, now: atTime)
            expectEqual(try fixture.store.runningEntries().count, 1)
            expectEqual(try fixture.store.runningEntries().first?.profileId, fixture.profileB.id)
        }
    }
}
