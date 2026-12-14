//
//  DayDataContainer.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 10/18/25.
//

import Foundation

/// Container for encoding/decoding day data array.
/// Maintains backwards compatibility with the original `Store` structure.
/// Shared between `UserDefaultsDataSource` and `ICloudDriveDataSource`; the latter decodes
/// with `decodeSkippingBadDays(from:)`.
struct DayDataContainer: Codable {
    let days: [DayData]
}

extension DayDataContainer {
    /// Decodes the container one day at a time, so a day that fails to decode is dropped
    /// instead of failing the whole file. Throws only when the file itself is not a container.
    static func decodeSkippingBadDays(from data: Data) throws -> (days: [DayData], skippedDayCount: Int) {
        let file = try JSONDecoder().decode(LossyFile.self, from: data)
        let days = file.days.compactMap(\.day)
        return (days, file.days.count - days.count)
    }

    /// Whether a save would keep everything in `data`: it decodes as a container, and re-encoding it gives
    /// back the same JSON. A day that fails to decode, a key a newer app version wrote, or a value this
    /// version clamps makes it `false`, as does a legacy format the file migrations rewrite.
    static func decodesLosslessly(_ data: Data) -> Bool {
        guard let container = try? JSONDecoder().decode(DayDataContainer.self, from: data),
              let reEncoded = try? JSONEncoder().encode(container),
              let original = try? JSONSerialization.jsonObject(with: data) as? NSDictionary
        else {
            return false
        }
        return original == (try? JSONSerialization.jsonObject(with: reEncoded)) as? NSDictionary
    }

    private struct LossyFile: Decodable {
        let days: [LossyDay]
    }

    private struct LossyDay: Decodable {
        let day: DayData?

        init(from decoder: Decoder) {
            day = try? DayData(from: decoder)
        }
    }
}
