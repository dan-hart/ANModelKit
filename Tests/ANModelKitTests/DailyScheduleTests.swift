import Foundation
import Testing
import ANModelKit

@Suite("Daily medication schedules")
struct DailyScheduleTests {
	typealias Plan = ANDailyMedicationSchedule

	@Test func fiveTimesAreIndependentOfLoggingDefaultsAndLimits() throws {
		let slots = try [1140, 480, 630, 750, 930].map { try #require(Plan.Slot(minuteOfDay: $0, amount: 1)) }
		let plan = try #require(Plan(unit: .milligram, dailyTotal: 5, slots: slots))
		#expect(plan.slots.map(\.minuteOfDay) == [480, 630, 750, 930, 1140])
		let medication = ANMedicationConcept(clinicalName: "Sample", dailySchedule: plan)
		#expect(medication.prescribedDoseAmount == nil)
		#expect(medication.prescribedUnit == nil)
		#expect(medication.maximumDailyDoseAmount == nil)
		let roundTrip = try JSONDecoder().decode(ANMedicationConcept.self, from: JSONEncoder().encode(medication))
		#expect(roundTrip == medication)
		#expect(roundTrip.redacted().dailySchedule == nil)
	}

	@Test func acceptsUnequalFractionsAndRejectsWrongTotals() throws {
		let early = try #require(Plan.Slot(minuteOfDay: 0, amount: 0.1))
		let late = try #require(Plan.Slot(minuteOfDay: 1439, amount: 0.2))
		let plan = try #require(Plan(unit: .milliliter, dailyTotal: 0.3, slots: [early, late]))
		#expect(try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan)) == plan)
		for total: Decimal in [0.2, 0.4, 0, -1, .nan] {
			#expect(Plan(unit: .milliliter, dailyTotal: total, slots: [early, late]) == nil)
		}
	}

	@Test func invalidAndDuplicateSlots() throws {
		#expect(Plan(unit: .tablet, dailyTotal: 1, slots: []) == nil)
		#expect(Plan.Slot(minuteOfDay: -1, amount: 1) == nil)
		#expect(Plan.Slot(minuteOfDay: 1440, amount: 1) == nil)
		for amount: Decimal in [0, -1, .nan] {
			#expect(Plan.Slot(minuteOfDay: 10, amount: amount) == nil)
		}
		let first = try #require(Plan.Slot(minuteOfDay: 10, amount: 1))
		let sameID = try #require(Plan.Slot(id: first.id, minuteOfDay: 15, amount: 1))
		let sameTime = try #require(Plan.Slot(minuteOfDay: 10, amount: 1))
		for duplicate in [sameID, sameTime] {
			#expect(Plan(unit: .tablet, dailyTotal: 2, slots: [first, duplicate]) == nil)
		}
	}

	@Test func invalidMetadataCannotBreakOlderRecords() throws {
		let medication = ANMedicationConcept(clinicalName: "Sample", minimumHoursBetweenDoses: 2, maximumDailyDoseAmount: 9)
		let bytes = try JSONEncoder().encode(medication)
		var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
		#expect(object["dailySchedule"] == nil)
		#expect(try JSONDecoder().decode(ANMedicationConcept.self, from: bytes) == medication)
		for minute in [-1, 90] {
			let slot: [String: Any] = ["id": UUID().uuidString, "minuteOfDay": minute, "amount": 1]
			let plan: [String: Any] = ["unit": "milligram", "dailyTotal": 5, "slots": [slot]]
			#expect(throws: DecodingError.self) {
				try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: plan))
			}
			object["dailySchedule"] = plan
			let decoded = try JSONDecoder().decode(ANMedicationConcept.self, from: JSONSerialization.data(withJSONObject: object))
			#expect(decoded == medication)
		}
	}

	@Test func stableIdentityAcrossEditsAndOlderPayloads() throws {
		let slot = try #require(Plan.Slot(minuteOfDay: 90, amount: 1))
		let plan = try #require(Plan(unit: .milligram, dailyTotal: 1, slots: [slot]))
		let later = try #require(Plan.Slot(id: slot.id, minuteOfDay: 120, amount: 2))
		let edited = try #require(Plan(id: plan.id, unit: .milligram, dailyTotal: 2, slots: [later]))
		#expect(edited.id == plan.id)
		#expect(edited.slots.first?.id == slot.id)
		let bytes = try JSONEncoder().encode(plan)
		var legacy = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
		legacy.removeValue(forKey: "id")
		let migrated = try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: legacy))
		#expect(migrated.id == slot.id)
		#expect(try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(migrated)) == migrated)
	}

	@Test func eventPreservesActualAndPlannedDosesSeparately() throws {
		let slot = try #require(Plan.Slot(minuteOfDay: 630, amount: 1))
		let plan = try #require(Plan(unit: .milligram, dailyTotal: 1, slots: [slot]))
		let medication = ANMedicationConcept(clinicalName: "Sample", dailySchedule: plan)
		let event = ANEventConcept(eventType: .doseTaken, medication: medication,
			dose: ANDoseConcept(amount: 0.5, unit: .milligram), scheduledDoseAmount: 1,
			scheduledDoseUnit: .milligram, scheduledSlotID: slot.id)
		let decoded = try JSONDecoder().decode(ANEventConcept.self, from: JSONEncoder().encode(event))
		#expect(decoded == event)
		#expect(decoded.dose?.amount == 0.5)
		#expect(decoded.scheduledDoseAmount == 1)
		#expect(decoded.redacted().scheduledSlotID == nil)
		#expect(decoded.redacted().medication?.dailySchedule == nil)
		let legacy = ANEventConcept(eventType: .doseTaken)
		#expect(try JSONDecoder().decode(ANEventConcept.self, from: JSONEncoder().encode(legacy)) == legacy)
	}
}
