// AgeSignal.swift The age range iOS shares where a law asks apps to read it.

import SwiftUI
@preconcurrency import DeclaredAgeRange

/// Where an age-assurance law applies (Texas, Utah, Louisiana, California from
/// 2027), iOS shares the person's age range on request. Asked once per launch;
/// the answer stays on this phone and never reaches the server.
@MainActor
enum AgeSignal {
    private static let key = "ageRange"

    /// The last answer: the range and how it was declared, or a refusal.
    struct Answer: Codable {
        let lowerBound: Int?
        let upperBound: Int?
        let declaration: String?
        let declined: Bool
        let date: Date
    }

    /// The gates follow the Texas categories: under 13, 13 to 15, 16 and 17, adult.
    static func request(_ ask: DeclaredAgeRangeAction) async {
        guard #available(iOS 26.2, *) else { return }
        guard (try? await AgeRangeService.shared.isEligibleForAgeFeatures) == true else { return }
        let answer: Answer
        do {
            switch try await ask(ageGates: 13, 16, 18) {
            case .sharing(let range):
                answer = Answer(lowerBound: range.lowerBound, upperBound: range.upperBound,
                                declaration: range.ageRangeDeclaration.map { String(describing: $0) },
                                declined: false, date: .now)
            case .declinedSharing:
                answer = Answer(lowerBound: nil, upperBound: nil, declaration: nil, declined: true, date: .now)
            @unknown default:
                return
            }
        } catch {
            return
        }
        if let data = try? JSONEncoder().encode(answer) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
