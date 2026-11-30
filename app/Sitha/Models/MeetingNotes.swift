import Foundation

/// Structured output produced by Claude for one meeting.
/// JSON keys are snake_case; Swift properties are camelCase (converted by the coders below).
struct MeetingNotes: Codable, Equatable {
    var title: String
    var summary: String
    var keyPoints: [String]
    var decisions: [Decision]
    var actionItems: [ActionItem]
    var executionPlan: ExecutionPlan
    var openQuestions: [String]
    var languagesDetected: [String]

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()
}

struct Decision: Codable, Equatable, Hashable {
    var decision: String
    var madeBy: String
    var timestamp: String
}

struct ActionItem: Codable, Equatable, Hashable {
    var task: String
    var owner: String
    var dueDate: String
    var priority: String
    var sourceQuote: String
    var timestamp: String

    var dueDateValue: Date? {
        Formatters.isoDay.date(from: dueDate)
    }
}

struct ExecutionPlan: Codable, Equatable {
    var objective: String
    var phases: [PlanPhase]
    var risks: [Risk]
    var successMetrics: [String]
    var nextCheckIn: String
}

struct PlanPhase: Codable, Equatable, Hashable {
    var name: String
    var timeframe: String
    var steps: [String]
    var owners: [String]
}

struct Risk: Codable, Equatable, Hashable {
    var risk: String
    var mitigation: String
}

// MARK: - JSON schema sent to Claude (structured outputs)

enum NotesSchema {
    private static let string: [String: Any] = ["type": "string"]

    private static func array(_ items: [String: Any]) -> [String: Any] {
        ["type": "array", "items": items]
    }

    private static func object(_ properties: [String: Any]) -> [String: Any] {
        [
            "type": "object",
            "properties": properties,
            "required": properties.keys.sorted(),
            "additionalProperties": false,
        ]
    }

    static var schema: [String: Any] {
        object([
            "title": string,
            "summary": string,
            "key_points": array(string),
            "decisions": array(object([
                "decision": string,
                "made_by": string,
                "timestamp": string,
            ])),
            "action_items": array(object([
                "task": string,
                "owner": string,
                "due_date": string,
                "priority": ["type": "string", "enum": ["high", "medium", "low"]] as [String: Any],
                "source_quote": string,
                "timestamp": string,
            ])),
            "execution_plan": object([
                "objective": string,
                "phases": array(object([
                    "name": string,
                    "timeframe": string,
                    "steps": array(string),
                    "owners": array(string),
                ])),
                "risks": array(object([
                    "risk": string,
                    "mitigation": string,
                ])),
                "success_metrics": array(string),
                "next_check_in": string,
            ]),
            "open_questions": array(string),
            "languages_detected": array(string),
        ])
    }
}

// MARK: - Markdown export (for Share sheet / WhatsApp / email)

extension MeetingNotes {
    func markdown(date: Date, duration: String) -> String {
        var md = "# \(title)\n"
        md += "_\(date.formatted(date: .long, time: .shortened)) · \(duration)_\n\n"
        md += "## Summary\n\(summary)\n\n"

        if !actionItems.isEmpty {
            md += "## Action items\n"
            for item in actionItems {
                var meta: [String] = []
                meta.append("Owner: \(item.owner.isEmpty ? "unassigned" : item.owner)")
                if !item.dueDate.isEmpty { meta.append("Due: \(item.dueDate)") }
                meta.append("Priority: \(item.priority)")
                md += "- [ ] **\(item.task)** (\(meta.joined(separator: " · ")))\n"
            }
            md += "\n"
        }

        if !decisions.isEmpty {
            md += "## Decisions\n"
            for d in decisions {
                md += "- \(d.decision)" + (d.madeBy.isEmpty ? "" : " (\(d.madeBy))") + "\n"
            }
            md += "\n"
        }

        md += "## Execution plan\n**Objective:** \(executionPlan.objective)\n\n"
        for phase in executionPlan.phases {
            md += "### \(phase.name)" + (phase.timeframe.isEmpty ? "" : " (\(phase.timeframe))") + "\n"
            for step in phase.steps { md += "- \(step)\n" }
            if !phase.owners.isEmpty { md += "_Owners: \(phase.owners.joined(separator: ", "))_\n" }
            md += "\n"
        }
        if !executionPlan.risks.isEmpty {
            md += "### Risks\n"
            for r in executionPlan.risks { md += "- \(r.risk) → \(r.mitigation)\n" }
            md += "\n"
        }
        if !executionPlan.successMetrics.isEmpty {
            md += "### Success metrics\n"
            for m in executionPlan.successMetrics { md += "- \(m)\n" }
            md += "\n"
        }
        if !executionPlan.nextCheckIn.isEmpty {
            md += "**Next check-in:** \(executionPlan.nextCheckIn)\n\n"
        }

        if !keyPoints.isEmpty {
            md += "## Key points\n"
            for p in keyPoints { md += "- \(p)\n" }
            md += "\n"
        }
        if !openQuestions.isEmpty {
            md += "## Open questions\n"
            for q in openQuestions { md += "- \(q)\n" }
            md += "\n"
        }
        md += "_Notes by Sitha_\n"
        return md
    }
}
