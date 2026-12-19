import AppKit

let image = NSImage(size: NSSize(width:1024,height:1024))
image.lockFocus()
let bg = NSBezierPath(roundedRect:NSRect(x:55,y:55,width:914,height:914),xRadius:205,yRadius:205)
func rgb(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat) -> NSColor {
    NSColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:1)
}
NSGradient(starting:rgb(9,26,32),ending:rgb(21,65,62))!.draw(in:bg,angle:78)
let outline = NSBezierPath()
let points:[NSPoint] = [.init(x:512,y:872),.init(x:824,y:692),.init(x:824,y:332),
                        .init(x:512,y:152),.init(x:200,y:332),.init(x:200,y:692)]
outline.move(to:points[0])
for point in points.dropFirst() { outline.line(to:point) }
outline.close()
outline.lineWidth = 37
outline.lineJoinStyle = .round
rgb(76,215,158).setStroke()
outline.stroke()
let leaf = NSBezierPath()
leaf.move(to:.init(x:337,y:347))
leaf.curve(to:.init(x:724,y:727),controlPoint1:.init(x:268,y:659),controlPoint2:.init(x:567,y:620))
leaf.curve(to:.init(x:337,y:347),controlPoint1:.init(x:699,y:441),controlPoint2:.init(x:614,y:261))
NSGradient(starting:rgb(44,200,135),ending:rgb(199,254,144))!.draw(in:leaf,angle:50)
let vein = NSBezierPath()
vein.move(to:.init(x:273,y:279))
vein.curve(to:.init(x:630,y:624),controlPoint1:.init(x:322,y:373),controlPoint2:.init(x:465,y:540))
vein.curve(to:.init(x:312,y:261),controlPoint1:.init(x:482,y:499),controlPoint2:.init(x:373,y:386))
vein.close()
rgb(14,46,44).setFill()
vein.fill()
image.unlockFocus()
for size in [16,32,128,256,512] {
    for scale in 1...2 {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in:NSRect(x:0,y:0,width:pixels,height:pixels))
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/App.iconset/icon_\(size)x\(size)\(suffix).png"))
    }
}
