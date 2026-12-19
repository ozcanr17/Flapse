import Foundation

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
let attacks = [0.36, 0.83, 1.34, 1.83, 2.33, 2.84, 3.32, 3.82, 4.33, 4.83, 5.32, 5.82, 6.33, 6.82, 7.32, 7.83, 8.31, 8.82, 9.32, 9.81, 10.33, 10.83]
let rate = 44_100.0
let length = Int(rate * 11.3)
var wave = Data("RIFF".utf8)
func append<T: FixedWidthInteger>(_ value: T) {
    var littleEndian = value.littleEndian
    withUnsafeBytes(of: &littleEndian) { wave.append(contentsOf: $0) }
}
append(UInt32(36 + length * 2))
wave.append(contentsOf: "WAVEfmt ".utf8)
append(UInt32(16))
append(UInt16(1))
append(UInt16(1))
append(UInt32(rate))
append(UInt32(rate) * 2)
append(UInt16(2))
append(UInt16(16))
wave.append(contentsOf: "data".utf8)
append(UInt32(length * 2))
wave.reserveCapacity(44 + length * 2)
for index in 0..<length {
    let t = Double(index) / rate
    let ambient = 0.024 * sin(2 * .pi * 220 * t) + 0.019 * sin(2 * .pi * 329.63 * t)
    let attack = attacks.last { $0 <= t }.map { t - $0 } ?? 1
    let accent = attack < 0.09 ? exp(-attack * 55) * (0.48 * sin(2 * .pi * 82 * attack) + 0.29 * sin(2 * .pi * 2050 * attack)) : 0
    append(Int16(max(-1, min(1, ambient + accent)) * Double(Int16.max)))
}
try wave.write(to: destination.appendingPathComponent("QA-Uneven-Beat.wav"), options: .atomic)
try JSONEncoder().encode(attacks).write(to: destination.appendingPathComponent("attacks.json"))
