import Foundation
import Testing
@testable import ANModelKit

@Suite("Friendly dose conversion")
struct FriendlyDoseConversionTests {
	@Test("Valid medication metadata and independent event snapshots survive a JSON round trip")
	func savedMetadataRoundTrips() throws {
		let id = UUID()
		let original = """
		{
			"id":"\(id.uuidString)",
			"eventType":"dose_taken",
			"date":0,
			"medication":{
				"id":"\(id.uuidString)",
				"clinicalName":"Example",
				"friendlyDoseConversion":{"friendlyUnit":"pill","measuredAmount":250,"measuredUnit":"milligram","linkedCountUnit":"tablet"}
			},
			"friendlyDoseConversion":{"friendlyUnit":"pill","measuredAmount":100,"measuredUnit":"milligram","linkedCountUnit":"tablet"}
		}
		"""
		let event = try JSONDecoder().decode(ANEventConcept.self, from: Data(original.utf8))
		let data = try JSONEncoder().encode(event)
		let document = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
		let medication = try #require(document["medication"] as? [String: Any])
		let medicationMetadata = try #require(medication["friendlyDoseConversion"] as? [String: Any])
		let snapshot = try #require(document["friendlyDoseConversion"] as? [String: Any])
		#expect(medicationMetadata["measuredAmount"] as? Int == 250)
		#expect(snapshot["measuredAmount"] as? Int == 100)
	}

	@Test("Legacy records decode and omit absent friendly conversion metadata when encoded")
	func legacyRecordsOmitMetadata() throws {
		let id = UUID()
		let legacy = """
		{"id":"\(id.uuidString)","eventType":"dose_taken","date":0,"medication":{"id":"\(id.uuidString)","clinicalName":"Example"}}
		"""
		let event = try JSONDecoder().decode(ANEventConcept.self, from: Data(legacy.utf8))
		#expect(event.friendlyDoseConversion == nil)
		#expect(event.medication?.friendlyDoseConversion == nil)

		let data = try JSONEncoder().encode(event)
		let document = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
		let medication = try #require(document["medication"] as? [String: Any])
		#expect(document["friendlyDoseConversion"] == nil)
		#expect(medication["friendlyDoseConversion"] == nil)
	}

	@Test("Malformed metadata does not discard its event or medication", arguments: [
		"false",
		"{}",
		"null",
		#"{"friendlyUnit":"unknown","measuredAmount":1,"measuredUnit":"milligram"}"#,
		#"{"friendlyUnit":"pill","measuredAmount":1,"measuredUnit":"unknown"}"#,
		#"{"friendlyUnit":"pill","measuredAmount":1,"measuredUnit":"milligram","linkedCountUnit":"unknown"}"#,
		#"{"friendlyUnit":"pill","measuredAmount":1,"measuredUnit":"milligram","linkedCountUnit":"gram"}"#,
		#"{"friendlyUnit":"pill","measuredAmount":0,"measuredUnit":"milligram"}"#,
		#"{"friendlyUnit":"pill","measuredAmount":1e200,"measuredUnit":"milligram"}"#,
		#"{"friendlyUnit":"custom","customSingular":" ","measuredAmount":1,"measuredUnit":"milliliter"}"#,
	])
	func invalidMetadataDoesNotDiscardParent(metadata: String) throws {
		let id = UUID()
		let original = """
		{
			"id":"\(id.uuidString)",
			"eventType":"dose_taken",
			"date":0,
			"medication":{"id":"\(id.uuidString)","clinicalName":"Example","friendlyDoseConversion":\(metadata)},
			"dose":{"id":"\(id.uuidString)","amount":2,"unit":"tablet"},
			"friendlyDoseConversion":\(metadata)
		}
		"""
		let event = try JSONDecoder().decode(ANEventConcept.self, from: Data(original.utf8))
		#expect(event.eventType == .doseTaken)
		#expect(event.medication?.clinicalName == "Example")
		#expect(event.dose?.amount == 2)
		#expect(event.friendlyDoseConversion == nil)
		#expect(event.medication?.friendlyDoseConversion == nil)
	}

	@Test("An invalid event snapshot leaves a valid medication conversion intact")
	func invalidSnapshotDoesNotDiscardValidMedicationMetadata() throws {
		let id = UUID()
		let original = """
		{
			"id":"\(id.uuidString)",
			"eventType":"dose_taken",
			"date":0,
			"medication":{
				"id":"\(id.uuidString)",
				"clinicalName":"Example",
				"friendlyDoseConversion":{"friendlyUnit":"pill","measuredAmount":250,"measuredUnit":"milligram"}
			},
			"friendlyDoseConversion":{"friendlyUnit":"pill","measuredAmount":0,"measuredUnit":"milligram"}
		}
		"""
		let event = try JSONDecoder().decode(ANEventConcept.self, from: Data(original.utf8))
		#expect(event.medication?.friendlyDoseConversion?.measuredAmount == 250)
		#expect(event.friendlyDoseConversion == nil)
	}

	@Test("Conversion amounts must be finite and positive", arguments: [Decimal.nan, .zero, Decimal(-1)])
	func rejectsInvalidAmount(amount: Decimal) {
		let conversion = ANFriendlyDoseConversion(friendlyUnit: .pill, measuredAmount: amount, measuredUnit: .milligram)
		#expect(conversion == nil)
	}

	@Test("Every predefined friendly and measured unit survives a conversion round trip", arguments: ANFriendlyDoseConversion.FriendlyUnit.allCases)
	func predefinedValuesRoundTrip(friendlyUnit: ANFriendlyDoseConversion.FriendlyUnit) throws {
		let amount = try #require(Decimal(string: "0.0000001234567890123456789"))
		for measuredUnit in ANFriendlyDoseConversion.MeasuredUnit.allCases {
			let original = try #require(ANFriendlyDoseConversion(
				friendlyUnit: friendlyUnit,
				customSingular: "custom label",
				measuredAmount: amount,
				measuredUnit: measuredUnit
			))
			let decoded = try JSONDecoder().decode(
				ANFriendlyDoseConversion.self,
				from: JSONEncoder().encode(original)
			)
			#expect(decoded == original)
			#expect(decoded.measuredAmount == amount)
			#expect(decoded.customSingular == (friendlyUnit == .custom ? "custom label" : nil))
		}
	}

	@Test("Explicit links can represent discrete items and existing drop or spoon doses", arguments: [
		ANUnitConcept.tablet, .drop, .teaspoon, .tablespoon,
	])
	func preservesExplicitLink(unit: ANUnitConcept) throws {
		let conversion = try #require(ANFriendlyDoseConversion(
			friendlyUnit: .scoop, measuredAmount: 5, measuredUnit: .milliliter, linkedCountUnit: unit
		))
		#expect(conversion.linkedCountUnit == unit)
	}

	@Test("Custom labels are trimmed when created or decoded")
	func customLabelNormalization() throws {
		let original = try #require(ANFriendlyDoseConversion(
			friendlyUnit: .custom,
			customSingular: "  scoopful  ",
			customPlural: "  scoopfuls  ",
			measuredAmount: 5,
			measuredUnit: .milliliter
		))
		let json = #"{"friendlyUnit":"custom","customSingular":"  scoopful  ","customPlural":"  scoopfuls  ","measuredAmount":5,"measuredUnit":"milliliter"}"#
		let decoded = try JSONDecoder().decode(ANFriendlyDoseConversion.self, from: Data(json.utf8))

		#expect(original.customSingular == "scoopful")
		#expect(original.customPlural == "scoopfuls")
		#expect(decoded == original)
	}

	@Test("Redaction scrubs custom labels in both medication and snapshot")
	func redactsCustomLabels() throws {
		let conversion = try #require(ANFriendlyDoseConversion(
			friendlyUnit: .custom,
			customSingular: "private singular",
			customPlural: "private plural",
			measuredAmount: 5,
			measuredUnit: .milliliter,
			linkedCountUnit: .teaspoon
		))
		let original = ANEventConcept(
			eventType: .doseTaken,
			medication: ANMedicationConcept(clinicalName: "Example", friendlyDoseConversion: conversion),
			friendlyDoseConversion: conversion
		)
		let redacted = original.redacted()
		let data = try JSONEncoder().encode(redacted)
		let decoded = try JSONDecoder().decode(ANEventConcept.self, from: data)
		let snapshot = try #require(decoded.friendlyDoseConversion)
		#expect(decoded == redacted)
		#expect(decoded.medication?.friendlyDoseConversion == snapshot)
		#expect(snapshot.customSingular == "[REDACTED]")
		#expect(snapshot.customPlural == "[REDACTED]")
		#expect(snapshot.friendlyUnit == .custom)
		#expect(snapshot.measuredAmount == 5)
		#expect(snapshot.measuredUnit == .milliliter)
		#expect(snapshot.linkedCountUnit == .teaspoon)
	}
}
