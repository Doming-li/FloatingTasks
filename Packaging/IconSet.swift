import AppKit

// Lay the generated tile on the standard macOS icon grid. Keep pixels outside
// the rounded silhouette completely clear at every Dock scale.
let source = NSImage(contentsOfFile:"Packaging/Logo.png")!
let iconset = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let sourceRect = NSRect(x:99,y:78,width:1040,height:1065)
source.size = NSSize(width:1254,height:1254)
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let size = points * scale
        let pixels = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let context = NSGraphicsContext(bitmapImageRep:pixels)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        let edge = CGFloat(size)
        let inset = (edge * 0.099).rounded()
        let frame = NSRect(x:inset,y:inset,width:edge-2*inset,height:edge-2*inset)
        let radius = frame.width * 0.288
        NSBezierPath(roundedRect:frame,xRadius:radius,yRadius:radius).addClip()
        source.draw(in:frame,from:sourceRect,operation:.copy,fraction:1)
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try pixels.representation(using:.png,properties:[:])!.write(to:iconset.appendingPathComponent(name))
    }
}
