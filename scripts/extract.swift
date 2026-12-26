import AppKit
// Preserve the unprofiled source's RGB samples. Only matte coverage changes.
let data = try Data(contentsOf: URL(fileURLWithPath:"Apple智能.png"))
let src = NSBitmapImageRep(data: data)!
let n = src.pixelsWide
precondition(n == src.pixelsHigh && src.bitsPerSample == 8 && src.samplesPerPixel == 3)
let raw = src.bitmapData!
func level(_ x:Int, _ y:Int) -> Int {
    let p = raw + y * src.bytesPerRow + x * (src.bitsPerPixel / 8)
    return Int(max(p[0], p[1], p[2]))
}
let dst = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:n, pixelsHigh:n, bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false, colorSpaceName:.deviceRGB, bitmapFormat:.alphaNonpremultiplied, bytesPerRow:n*4,bitsPerPixel:32)!
for y in 0..<n {
    for x in 0..<n {
        let p = raw + y * src.bytesPerRow + x * (src.bitsPerPixel / 8)
        let q = dst.bitmapData! + (y*n+x)*4
        let l = level(x,y)
        // The glow fades below 195. Reuse the nearest solid edge for
        // partially covered pixels to avoid carrying black into light mode.
        let alpha = max(0,min(255,(l-195)*6))
        var rgb = p
        if alpha > 0 && alpha < 255 {
            var best = 0
            for dy in -2...2 {
                for dx in -2...2 {
                    let score = level(x+dx,y+dy) - 4*(dx*dx+dy*dy)
                    if score > best {
                        best = score
                        rgb = p + dy * src.bytesPerRow + dx * (src.bitsPerPixel / 8)
                    }
                }
            }
        }
        for i in 0..<3 { q[i] = alpha == 0 ? 0 : rgb[i] }
        q[3] = UInt8(alpha)
    }
}
try dst.representation(using:.png, properties:[:])!.write(to:URL(fileURLWithPath:"Branding/AppIcon.icon/Assets/Ribbon.png"))
