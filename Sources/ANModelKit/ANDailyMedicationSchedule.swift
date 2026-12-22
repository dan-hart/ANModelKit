import Foundation

/// A repeating local calendar day in one unit. Its total is independent of any rolling dose limit.
public struct ANDailyMedicationSchedule: Identifiable, Sendable, Hashable, Codable {
	/// A stable dose time in wall-clock minutes after midnight, independent of UTC offsets.
	public struct Slot: Sendable, Hashable, Codable, Identifiable {
		public let id: UUID
		public let minuteOfDay: Int
		public let amount: Decimal

		public init?(id: UUID = UUID(), minuteOfDay: Int, amount: Decimal) {
			guard (0..<1440).contains(minuteOfDay), amount.isFinite, amount > 0 else { return nil }
			self.id = id
			self.minuteOfDay = minuteOfDay
			self.amount = amount
		}

		public init(from decoder: Decoder) throws {
			let values = try decoder.container(keyedBy: CodingKeys.self)
			guard let slot = try Self(
				id: values.decode(UUID.self, forKey: .id),
				minuteOfDay: values.decode(Int.self, forKey: .minuteOfDay),
				amount: values.decode(Decimal.self, forKey: .amount)
			) else {
				throw DecodingError.dataCorruptedError(forKey: .amount, in: values, debugDescription: "Invalid dose or time")
			}
			self = slot
		}
	}

	/// Preserved across edits. A replacement plan receives a new identity.
	public let id: UUID
	public let unit: ANUnitConcept
	public let dailyTotal: Decimal
	public let slots: [Slot]

	/// Require explicit amounts for every time. Never divide a total to infer individual doses.
	public init?(id: UUID = UUID(), unit: ANUnitConcept, dailyTotal: Decimal, slots: [Slot]) {
		guard dailyTotal.isFinite, dailyTotal > 0, !slots.isEmpty,
			Set(slots.map(\.id)).count == slots.count,
			Set(slots.map(\.minuteOfDay)).count == slots.count else { return nil }
		var sum = Decimal.zero
		for slot in slots {
			var amount = slot.amount
			var next = Decimal.zero
			guard NSDecimalAdd(&next, &sum, &amount, .plain) == .noError else { return nil }
			sum = next
		}
		guard sum == dailyTotal else { return nil }
		self.id = id
		self.unit = unit
		self.dailyTotal = dailyTotal
		self.slots = slots.sorted { $0.minuteOfDay < $1.minuteOfDay }
	}

	public init(from decoder: Decoder) throws {
		let values = try decoder.container(keyedBy: CodingKeys.self)
		let slots = try values.decode([Slot].self, forKey: .slots)
		// Existing prototype records had stable slot IDs but no schedule ID.
		guard let id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? slots.first?.id,
			let schedule = try Self(
			id: id, unit: values.decode(ANUnitConcept.self, forKey: .unit),
			dailyTotal: values.decode(Decimal.self, forKey: .dailyTotal),
			slots: slots
		) else {
			throw DecodingError.dataCorruptedError(forKey: .slots, in: values, debugDescription: "Invalid daily schedule")
		}
		self = schedule
	}
}
