//
//  DrawingContext.swift
//  sk-radio-clock
//
//  Created by Gary J.H. Atkinson on 2026-10-02.
//  Copyright © 2026 Stinky Kitten Ltd. All rights reserved.
//

/// Drawing operations check the optional render deadline before
/// modifying the framebuffer.
///
/// When a checkpoint observes expiry, the context latches cancellation
/// and subsequent checkpoints reject drawing work.
///
/// Drawing operations choose their checkpoints, such as one per scanline
/// or glyph. A unit accepted at a checkpoint finishes even if time expires
/// while it is being painted.
///
/// Callers should inspect the context status after rendering.

struct DrawingContext {

  enum Status {
    case active
    case deadlineExceeded
  }

  private(set) var status: Status = .active
  let framebuffer: UnsafeMutableBufferPointer<UInt32>
  let coverageScratch: UnsafeMutableBufferPointer<UInt8>
  let pixelFormat: PixelFormat
  let contextSize: PixelSize
  let renderDeadline: RenderDeadline?

  var fillColor: PixelColor32 = .white
  var strokeColor: PixelColor32 = .black

  /// Returns the number of scratch bytes required for the given surface.
  /// Nonpositive dimensions require zero bytes and cannot construct a context.
  static func requiredScratchBytes(for size: PixelSize) -> Int {
    size.width > 0 && size.height > 0 ? size.width : 0
  }

  /// Borrows the framebuffer and initialised scratch storage.
  /// The caller keeps both externally owned buffers valid and disjoint for all
  /// uses of this context. Drawing requires exclusive access to both buffers.
  /// Sequential contexts can borrow the same storage after the previous use ends.
  /// Returns nil for unsupported surfaces or insufficient buffer capacity.
  init?(
    framebuffer: UnsafeMutableBufferPointer<UInt32>,
    scratch: UnsafeMutableBufferPointer<UInt8>,
    contextSize: PixelSize,
    pixelFormat: PixelFormat,
    renderDeadline: RenderDeadline? = nil
  ) {
    guard pixelFormat == .bgrx8888, contextSize.width > 0, contextSize.height > 0 else { return nil }

    let (requiredPixels, overflow) =
      contextSize.width.multipliedReportingOverflow(by: contextSize.height)
    guard !overflow, framebuffer.count >= requiredPixels else { return nil }
    guard scratch.count >= Self.requiredScratchBytes(for: contextSize) else { return nil }

    self.framebuffer = framebuffer
    self.coverageScratch = scratch
    self.pixelFormat = pixelFormat
    self.contextSize = contextSize
    self.renderDeadline = renderDeadline
  }

  var canContinue: Bool { status == .active }

  /// Authorises the next drawing unit or latches cancellation on expiry.
  mutating func checkDeadline() -> Bool {
    // Without a deadline, drawing cannot enter a failed state.
    guard let renderDeadline else { return true }
    guard status == .active else { return false }

    if renderDeadline.hasExpired {
      self.status = .deadlineExceeded
      return false
    }
    return true
  }

  var contextFrame: PixelRect { PixelRect(origin: .zero, size: contextSize) }
  var drawingFrame: DrawingRect { contextFrame.drawingRect }

  func containsPixel(_ point: PixelPoint) -> Bool {
    point.x >= 0 && point.x < contextSize.width && point.y >= 0 && point.y < contextSize.height
  }
}

extension DrawingContext {
  /// Overwrites one in-bounds pixel with opaque RGB, ignoring the colour's alpha.
  /// Returns false on cancellation. An active out-of-bounds call is a no-op
  /// and does not sample the deadline.
  @discardableResult
  mutating func setPixel(at point: PixelPoint, to color: PixelColor32) -> Bool {
    guard canContinue else { return false }
    guard containsPixel(point) else { return true }
    guard checkDeadline() else { return false }

    framebuffer[point.y * contextSize.width + point.x] = color.xrgb8888
    return true
  }

  /// Blends one pixel using the colour's alpha. Returns false on cancellation.
  @discardableResult
  mutating func blendPixel(at point: PixelPoint, to color: PixelColor32) -> Bool {
    return blendPixel(at: point, to: color, withAlpha: UInt8(color.alpha))
  }

  /// Blends one in-bounds pixel using the supplied alpha. Returns false on cancellation.
  /// Transparent or out-of-bounds calls on an active context do not sample the deadline.
  @discardableResult
  mutating func blendPixel(at point: PixelPoint, to tint: PixelColor32, withAlpha alpha: UInt8) -> Bool {
    guard canContinue else { return false }
    guard alpha > 0, containsPixel(point) else { return true }
    guard checkDeadline() else { return false }
    paintPixel(at: point.y * contextSize.width + point.x, to: tint, withAlpha: alpha)
    return true
  }

  /// Paints at a linear pixel offset into the framebuffer.
  /// The caller supplies a valid offset and nonzero effective alpha and
  /// authorises the drawing unit before calling.
  func paintPixel(at offset: Int, to tint: PixelColor32, withAlpha alpha: UInt8) {
    if alpha == 255 {
      framebuffer[offset] = tint.xrgb8888
    } else {
      let blend = PreparedBlend(color: tint, alpha: alpha)
      framebuffer[offset] = blend.blend(over: framebuffer[offset])
    }
  }
}
