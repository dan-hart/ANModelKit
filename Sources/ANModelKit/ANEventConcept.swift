import Foundation

/// Types of events that can be logged for medication or dose: dose taken, reconciliation, symptom, or suspected side effect.
public enum ANEventType: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
	case doseTaken = "dose_taken"
	case reconcile = "reconcile"
	case suspectedSideEffect = "suspected_side_effect"
}


/// Represents a logged event (such as a dose taken, or a reconciliation).
public struct ANEventConcept: Identifiable, Codable, Equatable, Hashable, Sendable {
	/// Unique identifier for this event
	public let id: UUID
	/// The type of event (e.g., dose taken, reconcile)
	public var eventType: ANEventType
	/// The medication concept involved in the event (optional)
	public var medication: ANMedicationConcept?
	/// The dose concept involved in the event (optional)
	public var dose: ANDoseConcept?
	/// Snapshot of the medication conversion used when recording the event.
	public var friendlyDoseConversion: ANFriendlyDoseConversion?
	/// The date of the event
	public var date: Date
	/// Optional note associated with the event
	public var note: String?

	// MARK: - Additional Properties

	/// The scheduled dose amount (what was supposed to be taken)
	/// Used when the actual dose differs from the scheduled dose
	public var scheduledDoseAmount: Double?
	/// The scheduled dose unit (what unit was supposed to be taken)
	/// Used when the actual dose differs from the scheduled dose
	public var scheduledDoseUnit: ANUnitConcept?

	/// Explicit association with a reviewed daily time. Omitted during redaction.
	public var scheduledSlotID: UUID?

	/// Initialize a new event concept
	public init(
		id: UUID = UUID(),
		eventType: ANEventType,
		medication: ANMedicationConcept? = nil,
		dose: ANDoseConcept? = nil,
		date: Date = Date(),
		note: String? = nil,
		scheduledDoseAmount: Double? = nil,
		scheduledDoseUnit: ANUnitConcept? = nil,
		friendlyDoseConversion: ANFriendlyDoseConversion? = nil,
		scheduledSlotID: UUID? = nil
	) {
		self.id = id
		self.eventType = eventType
		self.medication = medication
		self.dose = dose
		self.friendlyDoseConversion = friendlyDoseConversion
		self.scheduledSlotID = scheduledSlotID
		self.date = date
		self.note = note
		self.scheduledDoseAmount = scheduledDoseAmount
		self.scheduledDoseUnit = scheduledDoseUnit
	}
	
	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)

		id = try container.decode(UUID.self, forKey: .id)
		eventType = try container.decode(ANEventType.self, forKey: .eventType)
		medication = try container.decodeIfPresent(ANMedicationConcept.self, forKey: .medication)
		dose = try container.decodeIfPresent(ANDoseConcept.self, forKey: .dose)
		date = try container.decode(Date.self, forKey: .date)
		note = try container.decodeIfPresent(String.self, forKey: .note)
		scheduledDoseAmount = try container.decodeIfPresent(Double.self, forKey: .scheduledDoseAmount)
		scheduledDoseUnit = try container.decodeIfPresent(ANUnitConcept.self, forKey: .scheduledDoseUnit)
		// A malformed or unknown conversion must never prevent the event from loading.
		scheduledSlotID = try? container.decodeIfPresent(UUID.self, forKey: .scheduledSlotID)
		friendlyDoseConversion = try? container.decodeIfPresent(ANFriendlyDoseConversion.self, forKey: .friendlyDoseConversion)
	}

	/// Create a redacted version with medication names and custom conversion labels scrubbed
	public func redacted() -> ANEventConcept {
		return ANEventConcept(
			id: id,
			eventType: eventType,
			medication: medication?.redacted(),
			dose: dose,
			date: date,
			note: note,
			scheduledDoseAmount: scheduledDoseAmount,
			scheduledDoseUnit: scheduledDoseUnit,
			friendlyDoseConversion: friendlyDoseConversion?.redacted()
		)
	}
}

