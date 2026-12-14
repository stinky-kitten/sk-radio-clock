# Engineering guidance

## Scope and verification

- Inspect the relevant source, tests and working-tree diff before changing code. Keep changes narrow and independently verifiable. Preserve all unrelated changes, including untracked work.
- Check the actual implementation against documented intent and targeted Git history. State uncertainties and report verification results. For investigations, respect the requested write and verification boundaries.

## Drawing

- Treat drawing as general-purpose code. Rasterisers depend on `SpanRasterTarget` and submit preclipped spans with constant or per-pixel geometric coverage and an explicit `.fill` or `.stroke` operation.
- The single span protocol, caller-owned deadline checkpoints, offset-based pixel painting and shared compositing arithmetic are in place.
- A short-lived `DrawingContext` borrows a framebuffer and disjoint scratch storage sized by `requiredScratchBytes(for:)`. Allocate scratch outside frame rendering, keep it valid and exclusive while drawing, and reuse it across sequential contexts. Shape calls obtain scratch internally.
- Public pixel operations are bounds-checked and manage their own deadline checks. Prioritise safety and clarity for individual pixels and use spans for bulk drawing.
- Drawing operations own deadline checkpoints. Rasterisers check between scanlines and let each accepted scanline finish, including its interior and edges. Internal painting, compositing and framebuffer access neither sample deadlines nor recheck latched cancellation.
- Span painting uses preclipped coordinates, calculates the initial framebuffer offset once and avoids redundant coordinate validation and address calculation. Internal framebuffer access uses offsets.
- Painting combines geometric coverage and paint opacity to calculate effective alpha. `PreparedBlend` shares the compositing arithmetic for effective alpha `1...254` and stays independent of framebuffer access and geometric coverage. Preserve the transparent and opaque fast paths and existing constant-span optimisations.
- Preserve fractional geometry, clipping, antialiasing, alpha semantics and cooperative cancellation. Verify output and deadline behaviour independently when changing drawing code.
- The analogue face draws each layer directly on every frame. Keep the optional Pico SDK selective SRAM placement and verify the final linked drawing and HUB75 symbols after toolchain or placement changes.
- Prefer simple changes to existing mechanisms. Confirm their contracts and callers before introducing abstractions or replacing a drawing path.

## Documentation

- Keep internal architecture, design decisions, rationale, engineering lessons and experimental findings in SK Space.
- Document public APIs in source and record significant internal contracts and invariants beside the implementation. Use repository documentation for consumer-facing usage, integration, requirements and relevant architecture. Keep actionable Codex guidance here and educational explanations on the website.
- Before significant architectural or implementation work, consult the relevant SK Space knowledge. Identify discrepancies between documented intent and code. Apply this guidance locally and report any access limits.
- See [Embedded Swift Radio Clock](https://chatgpt.com/space/page_d55bcb664ccc8191b001874db5ed80ea) for drawing decisions, [Knowledge Management](https://chatgpt.com/space/page_b5eb811c4f388191ba037613efbd2e4c) for documentation guidance and [Planning & Progress](https://chatgpt.com/space/page_041561ca07388191b869a0381947cae3) for sequencing.
