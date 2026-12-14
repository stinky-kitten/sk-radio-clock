//
//  PixelCompositingTests.swift
//  sk-radio-clock
//
//  Copyright © 2026 Stinky Kitten Ltd. All rights reserved.
//

import Testing

@testable import RadioClockLogic

@Test(
  "Intermediate blends and the public pixel fast paths match the integer RGB reference",
  arguments: [UInt32(0xff00_0000), 0xffff_ffff, 0x00ff_0000, 0x8000_ff00, 0xfe00_00ff, 0x3712_a456],
  [UInt8(0), 1, 2, 127, 128, 254, 255])
func preparedBlendEquivalence(_ source: UInt32, _ alpha: UInt8) throws {
  let color = PixelColor32(rawValue: source)
  let prepared = alpha > 0 && alpha < 255 ? PreparedBlend(color: color, alpha: alpha) : nil
  let destinations: [UInt32] = [
    0xff00_0000, 0xffff_ffff, 0xffff_0000, 0xff00_ff00, 0xff00_00ff,
    0xffca_3478, 0xff01_fe83, 0xfff1_091d,
  ]
  var framebuffer = destinations
  try framebuffer.withTestDrawingBuffers(for: PixelSize(width: destinations.count, height: 1)) { buffer, scratch in
    var context = try #require(
      DrawingContext(
        framebuffer: buffer, scratch: scratch, contextSize: PixelSize(width: destinations.count, height: 1),
        pixelFormat: .bgrx8888))
    for (index, destination) in destinations.enumerated() {
      let expected = preparedBlendReference(source: source, destination: destination, alpha: alpha)
      if let prepared {
        let actual = prepared.blend(over: destination)
        #expect(actual == expected, "Destination index \(index)")
        #expect(actual >> 24 == 255)
      }
      let completed = context.blendPixel(at: PixelPoint(x: index, y: 0), to: color, withAlpha: alpha)
      #expect(completed)
      #expect(buffer[index] == expected, "Destination index \(index)")
    }
  }
}

@Test("Transparent pixel painting preserves the destination word and opaque painting replaces it")
func paintingAlphaEndpoints() throws {
  let destination: UInt32 = 0x3412_a456
  var pixels = [destination, destination]
  try pixels.withTestDrawingBuffers(for: PixelSize(width: 2, height: 1)) { buffer, scratch in
    var context = try #require(
      DrawingContext(
        framebuffer: buffer, scratch: scratch, contextSize: PixelSize(width: 2, height: 1), pixelFormat: .bgrx8888))
    let transparent = context.blendPixel(at: .zero, to: .red, withAlpha: 0)
    let opaque = context.blendPixel(at: PixelPoint(x: 1, y: 0), to: .red, withAlpha: 255)
    #expect(transparent && opaque)
  }
  #expect(pixels == [destination, 0xffff_0000])
}

@Test(
  "Effective alpha rounds the product of coverage and paint opacity to the nearest byte",
  arguments: [
    (0, 255, 0), (255, 0, 0), (255, 255, 255), (255, 128, 128), (128, 255, 128),
    (127, 1, 0), (128, 1, 1), (1, 127, 0), (1, 128, 1), (254, 254, 253),
  ] as [(UInt8, UInt8, UInt8)])
func effectiveAlphaRounding(_ coverage: UInt8, _ paintAlpha: UInt8, _ expected: UInt8) {
  #expect(effectiveAlpha(coverage: coverage, paintAlpha: paintAlpha) == expected)
}

@Test(
  "Prepared blends round a single channel unit across the half-way threshold",
  arguments: [
    (127, 0xff00_0001),
    (128, 0xff01_0000),
  ] as [(UInt8, UInt32)])
func preparedBlendRounding(_ alpha: UInt8, _ expected: UInt32) {
  let color = PixelColor32(rawValue: 0x0001_0000)
  let actual = PreparedBlend(color: color, alpha: alpha).blend(over: 0xff00_0001)
  #expect(actual == expected)
}

private func preparedBlendReference(source: UInt32, destination: UInt32, alpha: UInt8) -> UInt32 {
  guard alpha > 0 else { return destination }
  let opacity = Int(alpha)
  var result: UInt32 = 0xff00_0000
  for shift in [16, 8, 0] {
    let sourceChannel = Int((source >> shift) & 255)
    let destinationChannel = Int((destination >> shift) & 255)
    let channel = (sourceChannel * opacity + destinationChannel * (255 - opacity) + 127) / 255
    result |= UInt32(channel) << shift
  }
  return result
}
