import Foundation

enum OfficialContentValidationError: Equatable {
    case missingSource
    case unsupportedSchema(Int)
    case staleCriticalRecord(String)
    case conflictingPositionRules(String)
}

/// 权威内容校验 + 读穿缓存（网络失败保留缓存数据）。
struct OfficialContentService {
    static let currentSchemaVersion = 1

    static func validate(_ payload: OfficialContentPayload) -> [OfficialContentValidationError] {
        var errors: [OfficialContentValidationError] = []
        if payload.schemaVersion != currentSchemaVersion {
            errors.append(.unsupportedSchema(payload.schemaVersion))
        }
        var positionConditions: [String: Set<String>] = [:]
        for record in payload.records {
            if record.officialPublisher.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || record.canonicalSourceURL.scheme != "https"
                || record.normalizedFacts.isEmpty {
                errors.append(.missingSource)
            }
            if record.checkedDate.isEmpty {
                errors.append(.staleCriticalRecord(record.id))
            }
            if record.kind == .positionRule {
                for fact in record.normalizedFacts {
                    let key = fact.components(separatedBy: "=").first?
                        .trimmingCharacters(in: .whitespaces) ?? fact
                    positionConditions[key, default: []].insert(record.id)
                }
            }
        }
        for (condition, ids) in positionConditions where ids.count > 1 {
            errors.append(.conflictingPositionRules(condition))
        }
        return errors
    }

    static func isStale(
        record: OfficialContentRecord,
        now: Date,
        calendar: Calendar = .beijingFixture
    ) -> Bool {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.dateFormat = "yyyy-MM-dd"
        guard let checked = formatter.date(from: record.checkedDate) else { return true }
        let days = calendar.dateComponents([.day], from: checked, to: now).day ?? 0
        return days > 7
    }

    /// 读穿缓存：抓取失败时保留缓存；成功时校验并更新缓存。
    static func readThrough(
        fetch: () async throws -> OfficialContentPayload,
        cache: inout OfficialContentSnapshot?
    ) async -> OfficialContentSnapshot {
        do {
            let payload = try await fetch()
            let errors = validate(payload)
            guard errors.isEmpty else {
                return OfficialContentSnapshot(
                    payload: cache?.payload,
                    checkedAt: cache?.checkedAt ?? .now,
                    lastError: "校验失败：\(String(describing: errors.first))"
                )
            }
            let snapshot = OfficialContentSnapshot(
                payload: payload,
                checkedAt: .now,
                lastError: nil
            )
            cache = snapshot
            return snapshot
        } catch {
            return OfficialContentSnapshot(
                payload: cache?.payload,
                checkedAt: cache?.checkedAt ?? .now,
                lastError: error.localizedDescription
            )
        }
    }
}

/// 职位匹配：列出命中/不确定/不满足条件并链接规则；绝不给出确定结论。
enum PositionMatchStatus: String, Equatable {
    case matched
    case uncertain
    case failed
}

struct PositionRuleMatch: Equatable {
    var condition: String
    var status: PositionMatchStatus
    var ruleSourceURL: URL
}

struct PositionEligibilityResult: Equatable {
    var matches: [PositionRuleMatch]
    var hasDefinitiveConclusion: Bool
}

struct PositionEligibilityMatcher {
    static func match(
        userFacts: [String: String],
        rules: [OfficialContentRecord]
    ) -> PositionEligibilityResult {
        let positionRules = rules.filter { $0.kind == .positionRule }
        let matches: [PositionRuleMatch] = positionRules.flatMap { rule in
            rule.normalizedFacts.map { condition in
                let parts = condition.components(separatedBy: "=")
                guard parts.count == 2 else {
                    return PositionRuleMatch(
                        condition: condition,
                        status: .uncertain,
                        ruleSourceURL: rule.canonicalSourceURL
                    )
                }
                let key = parts[0].trimmingCharacters(in: .whitespaces)
                let expected = parts[1].trimmingCharacters(in: .whitespaces)
                let status: PositionMatchStatus
                if let actual = userFacts[key] {
                    status = actual == expected ? .matched : .failed
                } else {
                    status = .uncertain
                }
                return PositionRuleMatch(
                    condition: condition,
                    status: status,
                    ruleSourceURL: rule.canonicalSourceURL
                )
            }
        }
        // 只有官方公告确认后才允许确定结论；本阶段恒为 false。
        return PositionEligibilityResult(
            matches: matches,
            hasDefinitiveConclusion: false
        )
    }
}
