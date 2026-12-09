import Foundation

/// Scales the quantity at the start of an ingredient line:
/// "1 1/2 cups flour" × 2 → "3 cups flour", "½ tsp salt" × 3 → "1½ tsp salt", "2-3 cloves" × 2 → "4–6 cloves".
enum IngredientScaler {
    static let unicodeFractions: [Character: Double] = [
        "½": 0.5, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "¼": 0.25, "¾": 0.75, "⅕": 0.2, "⅖": 0.4,
        "⅗": 0.6, "⅘": 0.8, "⅙": 1.0 / 6, "⅚": 5.0 / 6, "⅛": 0.125, "⅜": 0.375, "⅝": 0.625, "⅞": 0.875,
    ]

    static func scale(_ line: String, by factor: Double) -> String {
        guard abs(factor - 1) > 0.001 else { return line }
        let s = line
        var start = s.startIndex
        while start < s.endIndex, s[start] == " " { start = s.index(after: start) }
        guard let (first, afterFirst) = parseNumber(s, from: start) else { return line }

        var end = afterFirst
        var second: Double?
        var j = afterFirst
        while j < s.endIndex, s[j] == " " { j = s.index(after: j) }
        if j < s.endIndex, s[j] == "-" || s[j] == "–" {
            var k = s.index(after: j)
            while k < s.endIndex, s[k] == " " { k = s.index(after: k) }
            if let (v, e) = parseNumber(s, from: k) { second = v; end = e }
        } else if s[j...].lowercased().hasPrefix("to ") {
            var k = s.index(j, offsetBy: 3)
            while k < s.endIndex, s[k] == " " { k = s.index(after: k) }
            if let (v, e) = parseNumber(s, from: k) { second = v; end = e }
        }

        var text = format(first * factor)
        if let second { text += "–" + format(second * factor) }
        return String(s[s.startIndex..<start]) + text + String(s[end...])
    }

    static func parseNumber(_ s: String, from start: String.Index) -> (Double, String.Index)? {
        guard start < s.endIndex else { return nil }
        if let f = unicodeFractions[s[start]] { return (f, s.index(after: start)) }
        guard let (whole, afterWhole) = readDecimal(s, from: start) else { return nil }
        var i = afterWhole
        if i < s.endIndex, s[i] == "/" || s[i] == "⁄" {
            if let (den, e) = readInt(s, from: s.index(after: i)), den > 0 {
                return (whole / Double(den), e)
            }
            return (whole, i)
        }
        if i < s.endIndex, let f = unicodeFractions[s[i]] { return (whole + f, s.index(after: i)) }
        if i < s.endIndex, s[i] == " " {
            let k = s.index(after: i)
            if k < s.endIndex, let f = unicodeFractions[s[k]] { return (whole + f, s.index(after: k)) }
            if let (num, e1) = readInt(s, from: k), e1 < s.endIndex, s[e1] == "/" || s[e1] == "⁄",
               let (den, e2) = readInt(s, from: s.index(after: e1)), den > 0 {
                return (whole + Double(num) / Double(den), e2)
            }
        }
        i = afterWhole
        return (whole, i)
    }

    private static func readInt(_ s: String, from start: String.Index) -> (Int, String.Index)? {
        var i = start
        var digits = ""
        while i < s.endIndex, s[i].isASCII, s[i].isNumber {
            digits.append(s[i])
            i = s.index(after: i)
        }
        guard !digits.isEmpty, let v = Int(digits) else { return nil }
        return (v, i)
    }

    private static func readDecimal(_ s: String, from start: String.Index) -> (Double, String.Index)? {
        guard let (intPart, afterInt) = readInt(s, from: start) else { return nil }
        var i = afterInt
        if i < s.endIndex, s[i] == "." {
            let k = s.index(after: i)
            var frac = ""
            var m = k
            while m < s.endIndex, s[m].isASCII, s[m].isNumber { frac.append(s[m]); m = s.index(after: m) }
            if !frac.isEmpty, let v = Double("\(intPart).\(frac)") {
                i = m
                return (v, i)
            }
        }
        return (Double(intPart), i)
    }

    static func format(_ v: Double) -> String {
        if v <= 0 { return "0" }
        let whole = v.rounded(.down)
        let frac = v - whole
        if frac < 0.04 { return String(Int(whole)) }
        if frac > 0.96 { return String(Int(whole) + 1) }
        let options: [(Double, String)] = [
            (0.125, "⅛"), (0.25, "¼"), (1.0 / 3, "⅓"), (0.375, "⅜"), (0.5, "½"),
            (0.625, "⅝"), (2.0 / 3, "⅔"), (0.75, "¾"), (0.875, "⅞"),
        ]
        if let best = options.min(by: { abs($0.0 - frac) < abs($1.0 - frac) }), abs(best.0 - frac) < 0.04 {
            return whole > 0 ? "\(Int(whole))\(best.1)" : best.1
        }
        let f = NumberFormatter()
        f.minimumIntegerDigits = 1
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }
}
