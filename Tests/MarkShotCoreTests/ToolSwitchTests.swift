import Testing
@testable import MarkShotCore

@Suite struct ToolSwitchTests {
    @Test func switchingToAnotherDrawingToolClearsSelection() {
        #expect(Tool.shouldClearSelection(from: .arrow, to: .highlight))
        #expect(Tool.shouldClearSelection(from: .text, to: .arrow))
        #expect(Tool.shouldClearSelection(from: .select, to: .rect))
        #expect(Tool.shouldClearSelection(from: .rect, to: .crop))
    }

    @Test func switchingToSelectKeepsSelection() {
        for tool in Tool.allCases {
            #expect(!Tool.shouldClearSelection(from: tool, to: .select))
        }
    }

    @Test func stayingOnTheSameToolKeepsSelection() {
        for tool in Tool.allCases {
            #expect(!Tool.shouldClearSelection(from: tool, to: tool))
        }
    }

    @Test func everyDifferentNonSelectTargetClears() {
        for from in Tool.allCases {
            for to in Tool.allCases where to != from && to != .select {
                #expect(Tool.shouldClearSelection(from: from, to: to))
            }
        }
    }
}
