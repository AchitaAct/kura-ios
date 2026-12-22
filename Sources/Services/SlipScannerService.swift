import Foundation
import UIKit
import Vision

struct SlipScanResult {
    var amount: Double?
    var date: Date?
    var title: String?
    var rawText: String
}

enum SlipScannerService {
    /// Runs on-device Apple Vision OCR (Thai + English) on a bank slip image.
    static func scan(imageData: Data) async -> SlipScanResult {
        guard let uiImage = UIImage(data: imageData),
              let cgImage = uiImage.cgImage else {
            return SlipScanResult(amount: nil, date: nil, title: nil, rawText: "")
        }

        let lines: [String] = await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { req, _ in
                let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
                let recognized = observations.compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: recognized)
            }
            request.recognitionLanguages = ["th-TH", "en-US"]
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: [])
            }
        }

        return parseThaiBankSlip(lines: lines)
    }

    private static func parseThaiBankSlip(lines: [String]) -> SlipScanResult {
        let joined = lines.joined(separator: "\n")
        let amount = extractAmount(from: lines)
        let title = extractPayeeOrTitle(from: lines)
        let date = extractDate(from: lines)
        return SlipScanResult(amount: amount, date: date, title: title, rawText: joined)
    }

    private static func extractAmount(from lines: [String]) -> Double? {
        let feeKeywords = ["ค่าธรรมเนียม", "fee", "ยอดคงเหลือ", "balance"]
        let amountKeywords = ["จำนวนเงิน", "จำนวน", "amount", "ยอดโอน", "ยอดชำระ", "total", "บาท", "thb"]
        let regex = try? NSRegularExpression(pattern: #"(?<!\d)(\d{1,3}(?:,\d{3})*(?:\.\d{2})|\d+\.\d{2})(?!\d)"#)

        var prioritizedCandidates: [Double] = []
        var fallbackCandidates: [Double] = []

        for (index, rawLine) in lines.enumerated() {
            let low = rawLine.lowercased()
            let prevLow = index > 0 ? lines[index - 1].lowercased() : ""

            // Skip fee / balance lines
            if feeKeywords.contains(where: { low.contains($0) || prevLow.contains($0) }) {
                continue
            }

            guard let regex else { continue }
            let ns = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))
            for m in matches {
                let token = ns.substring(with: m.range).replacingOccurrences(of: ",", with: "")
                guard let val = Double(token), val > 0.0, val < 10_000_000 else { continue }
                if amountKeywords.contains(where: { low.contains($0) || prevLow.contains($0) }) {
                    prioritizedCandidates.append(val)
                } else {
                    fallbackCandidates.append(val)
                }
            }
        }

        if let firstPrioritized = prioritizedCandidates.first {
            return firstPrioritized
        }
        return fallbackCandidates.max()
    }

    private static func extractPayeeOrTitle(from lines: [String]) -> String? {
        let toMarkers = ["ไปยัง", "ผู้รับ", "to", "จ่ายให้", "ร้านค้า", "merchant"]
        for (idx, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let low = trimmed.lowercased()
            if toMarkers.contains(where: { low == $0 || low.hasPrefix($0 + " ") || low.hasPrefix($0 + ":") }) {
                // Check remainder on same line or next line
                let parts = trimmed.components(separatedBy: ":")
                if parts.count > 1 {
                    let after = parts.dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespacesAndNewlines)
                    if after.count >= 2 { return after }
                }
                if idx + 1 < lines.count {
                    let next = lines[idx + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                    if next.count >= 2 && !next.contains("xxx") && !next.contains("XXX") {
                        return next
                    }
                }
            }
        }
        if lines.contains(where: { $0.contains("พร้อมเพย์") || $0.lowercased().contains("promptpay") }) {
            return "โอนพร้อมเพย์"
        }
        if lines.contains(where: { $0.contains("จ่ายบิล") || $0.lowercased().contains("bill payment") }) {
            return "จ่ายบิล"
        }
        return nil
    }

    private static func extractDate(from lines: [String]) -> Date? {
        let thaiMonths: [(String, Int)] = [
            ("ม.ค.", 1), ("ก.พ.", 2), ("มี.ค.", 3), ("เม.ย.", 4),
            ("พ.ค.", 5), ("มิ.ย.", 6), ("ก.ค.", 7), ("ส.ค.", 8),
            ("ก.ย.", 9), ("ต.ค.", 10), ("พ.ย.", 11), ("ธ.ค.", 12)
        ]
        let engMonths: [(String, Int)] = [
            ("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4),
            ("may", 5), ("jun", 6), ("jul", 7), ("aug", 8),
            ("sep", 9), ("oct", 10), ("nov", 11), ("dec", 12)
        ]

        let cal = Calendar(identifier: .gregorian)
        for line in lines {
            for (abbr, m) in thaiMonths {
                if let range = line.range(of: abbr) {
                    let prefix = String(line[..<range.lowerBound])
                    let suffix = String(line[range.upperBound...])
                    let dayStr = prefix.components(separatedBy: CharacterSet.decimalDigits.inverted).last(where: { !$0.isEmpty }) ?? ""
                    let yearStr = suffix.components(separatedBy: CharacterSet.decimalDigits.inverted).first(where: { !$0.isEmpty }) ?? ""
                    if let d = Int(dayStr), (1...31).contains(d), var y = Int(yearStr) {
                        if y < 100 { y += 2500 }
                        if y > 2400 { y -= 543 }
                        if (2020...2035).contains(y) {
                            return cal.date(from: DateComponents(year: y, month: m, day: d))
                        }
                    }
                }
            }
            let low = line.lowercased()
            for (abbr, m) in engMonths {
                if let range = low.range(of: abbr) {
                    let prefix = String(low[..<range.lowerBound])
                    let suffix = String(low[range.upperBound...])
                    let dayStr = prefix.components(separatedBy: CharacterSet.decimalDigits.inverted).last(where: { !$0.isEmpty }) ?? ""
                    let yearStr = suffix.components(separatedBy: CharacterSet.decimalDigits.inverted).first(where: { !$0.isEmpty }) ?? ""
                    if let d = Int(dayStr), (1...31).contains(d), var y = Int(yearStr) {
                        if y < 100 { y += 2000 }
                        if (2020...2035).contains(y) {
                            return cal.date(from: DateComponents(year: y, month: m, day: d))
                        }
                    }
                }
            }
        }
        return nil
    }
}
