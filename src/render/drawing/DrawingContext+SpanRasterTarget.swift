//
//  DrawingContext+SpanRasterTarget.swift
//  sk-radio-clock
//
//  Created by Gary J.H. Atkinson on 2026-10-21.
//  Copyright © 2026 Stinky Kitten Ltd. All rights reserved.
//

extension DrawingContext: SpanRasterTarget {
  mutating func paintSpan(
    y: Int,
    from x: Int,
    to endX: Int,
    coverage: UInt8,
    operation: DrawingOperation
  ) {
    guard coverage > 0 else { return }

    let color: PixelColor32
    switch operation {
    case .fill:
      color = fillColor
    case .stroke:
      color = strokeColor
    }

    let alpha = effectiveAlpha(coverage: coverage, paintAlpha: UInt8(color.alpha))
    guard alpha > 0 else { return }

    if alpha == 255 {
      writeOpaqueSpan(y: y, from: x, to: endX, color: color)
    } else {
      writeBlendedSpan(y: y, from: x, to: endX, color: color, effectiveAlpha: alpha)
    }
  }

  #if SK_RADIO_CLOCK_CIRCLE_IN_SRAM
    @section(".time_critical.drawing.variable_span")
  #endif
  mutating func paintSpan(
    y: Int,
    from x: Int,
    coverage: Span<UInt8>,
    operation: DrawingOperation
  ) {
    guard !coverage.isEmpty else { return }

    let color: PixelColor32
    switch operation {
    case .fill:
      color = fillColor
    case .stroke:
      color = strokeColor
    }

    let paintAlpha = UInt8(color.alpha)
    guard paintAlpha > 0 else { return }

    let startOffset = y * contextSize.width + x
    for index in 0..<coverage.count {
      let alpha = effectiveAlpha(coverage: coverage[index], paintAlpha: paintAlpha)
      guard alpha > 0 else { continue }

      paintPixel(at: startOffset + index, to: color, withAlpha: alpha)
    }
  }
}

/// Combines 8-bit geometric coverage and paint opacity, rounding to the nearest byte.
func effectiveAlpha(coverage: UInt8, paintAlpha: UInt8) -> UInt8 {
  UInt8((UInt32(coverage) * UInt32(paintAlpha) + 127) / 255)
}
