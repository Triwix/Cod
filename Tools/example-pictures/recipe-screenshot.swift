import AppKit
let W=900.0,H=1950.0,k=1.5
let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:900,pixelsHigh:1950,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double)->NSRect{NSRect(x:x*k,y:H-(y+h)*k,width:w*k,height:h*k)}
NSColor(srgbRed:0.992,green:0.988,blue:0.973,alpha:1).setFill(); NSRect(x:0,y:0,width:W,height:H).fill()
let ink=NSColor(srgbRed:0.12,green:0.11,blue:0.10,alpha:1), soft=NSColor(srgbRed:0.42,green:0.40,blue:0.37,alpha:1)
NSImage(contentsOfFile:"panL.png")!.draw(in:rect(0,0,600,470))
func text(_ s:String,_ x:Double,_ y:Double,_ size:Double,_ w:NSFont.Weight,_ c:NSColor,center:Bool=false){
  let a=NSAttributedString(string:s,attributes:[.font:NSFont.systemFont(ofSize:size*k,weight:w),.foregroundColor:c]); let z=a.size()
  a.draw(at:NSPoint(x:x*k-(center ? z.width/2:0),y:H-y*k-z.height)) }
text("Pancakes",36,494,46,.bold,ink); text("Serves 4 · 25 minutes",36,556,28,.regular,soft)
let steps=["Whisk 2 eggs with 1 cup milk","Fold in 1½ cups flour, 1 tbsp sugar","Rest the batter 10 minutes","Cook 2 min a side on medium heat"]
for (i,s) in steps.enumerated(){ let y=640+Double(i)*96; ink.setFill(); NSBezierPath(ovalIn:rect(36,y,46,46)).fill(); text("\(i+1)",59,y+8.5,24,.bold,.white,center:true); text(s,102,y+6,28,.regular,ink) }
NSColor(srgbRed:0.93,green:0.91,blue:0.85,alpha:1).setFill(); NSBezierPath(roundedRect:rect(36,1070,528,176),xRadius:36,yRadius:36).fill()
text("Tip",66,1094,28,.bold,ink); text("A drop of water should",66,1140,27,.regular,ink); text("dance on a ready pan.",66,1180,27,.regular,ink)
try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"screenshot.png"))
