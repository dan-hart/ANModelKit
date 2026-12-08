import Foundation

/// A medication-specific equivalence between one familiar unit and a measured amount.
public struct ANFriendlyDoseConversion: Codable, Hashable, Sendable {
	public enum FriendlyUnit: String, Codable, CaseIterable, Sendable {
		case pill
		case capsule
		case cup
		case shot
		case puff
		case patch
		case drop
		case spray
		case scoop
		case application
		case custom
	}

	public enum MeasuredUnit: String, Codable, CaseIterable, Sendable {
		case milligram
		case gram
		case microgram
		case milliliter
		case liter
		/// Avoirdupois ounce of mass.
		case ounce
		/// United States customary fluid ounce of volume.
		case usFluidOunce
	}

	public let friendlyUnit: FriendlyUnit
	/// The user-provided singular name for a custom unit.
	public private(set) var customSingular: String?
	/// The user-provided plural name for a custom unit, when supplied.
	public private(set) var customPlural: String?
	/// The amount of the measured unit equivalent to one friendly unit.
	public let measuredAmount: Decimal
	public let measuredUnit: MeasuredUnit
	/// An explicitly linked app unit corresponding to one friendly unit.
	public let linkedCountUnit: ANUnitConcept?

	public init?(
		friendlyUnit: FriendlyUnit,
		customSingular: String? = nil,
		customPlural: String? = nil,
		measuredAmount: Decimal,
		measuredUnit: MeasuredUnit,
		linkedCountUnit: ANUnitConcept? = nil
	) {
		guard measuredAmount.isFinite, measuredAmount > .zero else { return nil }
		if let linkedCountUnit {
			// Drop and spoon doses can be explicitly linked as a count of the named measure.
			guard linkedCountUnit.isCountBased || [.drop, .teaspoon, .tablespoon].contains(linkedCountUnit) else {
				return nil
			}
		}

		if friendlyUnit == .custom {
			guard let name = customSingular?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
				return nil
			}
			let plural = customPlural?.trimmingCharacters(in: .whitespacesAndNewlines)
			self.customSingular = name
			self.customPlural = plural.flatMap { $0.isEmpty ? nil : $0 }
		}

		self.friendlyUnit = friendlyUnit
		self.measuredAmount = measuredAmount
		self.measuredUnit = measuredUnit
		self.linkedCountUnit = linkedCountUnit
	}

	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		guard let conversion = try Self(
			friendlyUnit: container.decode(FriendlyUnit.self, forKey: .friendlyUnit),
			customSingular: container.decodeIfPresent(String.self, forKey: .customSingular),
			customPlural: container.decodeIfPresent(String.self, forKey: .customPlural),
			measuredAmount: container.decode(Decimal.self, forKey: .measuredAmount),
			measuredUnit: container.decode(MeasuredUnit.self, forKey: .measuredUnit),
			linkedCountUnit: container.decodeIfPresent(ANUnitConcept.self, forKey: .linkedCountUnit)
		) else {
			throw DecodingError.dataCorrupted(.init(
				codingPath: decoder.codingPath,
				debugDescription: "Invalid friendly dose conversion"
			))
		}
		self = conversion
	}

	func redacted() -> Self {
		var conversion = self
		conversion.customSingular = customSingular.map { _ in "[REDACTED]" }
		conversion.customPlural = customPlural.map { _ in "[REDACTED]" }
		return conversion
	}
}
