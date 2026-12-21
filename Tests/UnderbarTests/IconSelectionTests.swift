import AppKit
import Testing

@testable import Underbar

struct IconSelectionTests {
    private let order = (0..<10).map { RowKey(source: "app.example.\($0)") }

    @Test func shiftUsesTheOriginalAnchorInBothDirections() {
        var selection = IconSelection()
        selection.click(order[4], in: .left, order: order, modifiers: [])
        selection.click(order[7], in: .left, order: order, modifiers: .shift)
        #expect(selection.keys == Set(order[4...7]))
        selection.click(order[2], in: .left, order: order, modifiers: .shift)
        #expect(selection.keys == Set(order[2...4]))
        selection.click(order[3], in: .left, order: order, modifiers: .shift)
        #expect(selection.keys == Set(order[3...4]))
        #expect(selection.anchor == order[4])
    }

    @Test func commandTogglesIndividualKeysAcrossTheTwoSources() {
        var s = IconSelection()
        s.click(order[0], in: .left, order: order, modifiers: .command)
        s.click(order[9], in: .top, order: order, modifiers: .command)
        #expect(s.keys == [order[0], order[9]])
        s.click(order[6], in: .top, order: order, modifiers: [.command, .shift])
        #expect(s.keys == Set([order[0]] + order[6...9]))
        s.click(order[0], in: .left, order: order, modifiers: .command)
        #expect(!s.contains(order[0], in: .left))
        #expect(s.keys == Set(order[6...9]))
        #expect(!s.contains(order[8], in: .bottom))
    }

    @Test func switchingToTheBottomResetsTheSourceAnchor() {
        var s = IconSelection()
        s.click(order[0], in: .left, order: order, modifiers: [])
        s.click(order[3], in: .bottom, order: order, modifiers: .shift)
        #expect(s.keys == [order[3]])
        #expect(s.anchor == order[3])
        s.click(order[2], in: .bottom, order: order, modifiers: .command)
        s.click(order[3], in: .bottom, order: order, modifiers: [])
        #expect(s.keys == [order[3]])
        s.clear()
        #expect(s.keys.isEmpty && s.anchor == nil)
    }

    @Test func shrinkingMarqueeUsesTheSelectionFromMouseDown() {
        var s = IconSelection()
        s.selectAll(Array(order[1...2]), in: .left)
        let initial = s
        s.enclose(Array(order[2...5]), in: .left, startingWith: initial, modifiers: .command)
        #expect(s.keys == [order[1], order[3], order[4], order[5]])
        s.enclose([order[4]], in: .left, startingWith: initial, modifiers: .command)
        #expect(s.keys == [order[1], order[2], order[4]])
        s.enclose([], in: .left, startingWith: initial, modifiers: .command)
        #expect(s.keys == initial.keys)
        s.enclose([order[2], order[3]], in: .left, startingWith: initial, modifiers: .shift)
        #expect(s.keys == Set(order[1...3]))
        s.enclose([], in: .left, startingWith: initial, modifiers: [])
        #expect(s.keys.isEmpty)
    }

    @Test func hitTestingClipsOffscreenItemsAndKeepsSourceAndBottomSeparate() {
        var frames = IconFrames()
        frames.areas[.left] = CGRect(x: 0, y: 0, width: 140, height: 90)
        frames.viewports[.left] = CGRect(x: 10, y: 15, width: 120, height: 65)
        frames.frames[.left] = [
            order[0]: CGRect(x: 12, y: -30, width: 38, height: 33),
            order[1]: CGRect(x: 55, y: 14, width: 38, height: 33),
        ]
        frames.viewports[.bottom] = CGRect(x: 0, y: 100, width: 200, height: 44)
        frames.frames[.bottom] = [order[0]: CGRect(x: 6, y: 101, width: 36, height: 40)]
        let rect = CGRect(x: 0, y: -30, width: 200, height: 200)
        #expect(frames.area(at: CGPoint(x: 5, y: 4)) == .left)
        #expect(frames.hits(in: rect, from: .left, order: order) == [order[1]])
        #expect(frames.hits(in: rect, from: .bottom, order: order) == [order[0]])
        #expect(frames.hits(in: rect, from: .left, order: order, scrolled: true) == [order[0], order[1]])
        #expect(frames.hit(at: CGPoint(x: 62, y: 14), in: .left, order: order) == nil)
        #expect(frames.hit(at: CGPoint(x: 62, y: 16), in: .left, order: order) == order[1])
        frames.frames[.left]?[order[2]] = CGRect(x: 55, y: 14, width: 38, height: 33)
        #expect(frames.hit(at: CGPoint(x: 62, y: 16), in: .left, order: [order[2]]) == order[2])
    }

    @Test func edgeScrollingStopsAtBothEndsAndOutsideTheCorrectAxis() {
        var f = IconFrames()
        f.viewports[.bottom] = CGRect(x: 0, y: 200, width: 250, height: 48)
        f.scroll[.bottom] = ScrollRange(offset: 96, limit: 100)
        #expect(f.nextScroll(at: CGPoint(x: 245, y: 210), in: .bottom)?.offset == 100)
        #expect(f.nextScroll(at: CGPoint(x: 245, y: 105), in: .bottom) == nil)
        #expect(f.nextScroll(at: CGPoint(x: 110, y: 220), in: .bottom) == nil)
        f.scroll[.bottom] = ScrollRange(offset: 100, limit: 100)
        #expect(f.nextScroll(at: CGPoint(x: 260, y: 223), in: .bottom) == nil)
        f.viewports[.top] = CGRect(x: 300, y: 30, width: 125, height: 110)
        f.scroll[.top] = ScrollRange(offset: 3, limit: 28)
        #expect(f.nextScroll(at: CGPoint(x: 360, y: 33), in: .top)?.offset == 0)
        #expect(f.nextScroll(at: CGPoint(x: 360, y: 135), in: .top)?.offset == 13)
        #expect(f.nextScroll(at: CGPoint(x: 140, y: 135), in: .top) == nil)
    }

    @Test func groupInsertionPreservesOrderAndHandlesOverlappingDestinations() {
        var row = RowArrangement()
        row.add(Array(order[0...5]))
        row.place(Array(order[1...3]), at: 2)
        #expect(row.keys == Array(order[0...5]))
        row.place([order[1], order[3], order[3]], at: 6)
        #expect(row.keys == [order[0], order[2], order[4], order[5], order[1], order[3]])
        row.place([order[1], order[3]], at: 0)
        #expect(row.keys == [order[1], order[3], order[0], order[2], order[4], order[5]])
        row.add([order[1], order[6], order[6]])
        #expect(row.keys.last == order[6] && row.keys.count == 7 && row.valid)
    }

    @Test func groupStepMovesDisjointRunsOneSlotWithoutReversingThem() {
        var row = RowArrangement()
        row.add(Array(order[0...6]))
        let moving: Set<RowKey> = [order[1], order[2], order[5]]
        row.step(moving, by: -1)
        #expect(row.keys == [order[1], order[2], order[0], order[3], order[5], order[4], order[6]])
        row.step(moving, by: 1)
        #expect(row.keys == Array(order[0...6]))
        row.step(Set(row.keys), by: 1)
        #expect(row.keys == Array(order[0...6]))
    }
}
