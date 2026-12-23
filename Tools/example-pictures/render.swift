import Metal
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
// usage: r <metal> <kernel> <w> <h> <spp> <frames> <outprefix> [only]
let a = CommandLine.arguments
let dev = MTLCreateSystemDefaultDevice()!
let lib = try! dev.makeLibrary(source: String(contentsOfFile: a[1], encoding: .utf8), options: nil)
let pso = try! dev.makeComputePipelineState(function: lib.makeFunction(name: a[2])!)
let w = Int(a[3])!, h = Int(a[4])!, spp = Int(a[5])!, frames = Int(a[6])!, out = a[7]
let only = a.count > 8 ? a[8].split(separator: ",").map { Int($0)! } : Array(0..<frames)
let q = dev.makeCommandQueue()!
struct U { var res: SIMD2<Float>; var time: Float; var spp: Float; var idx: Float; var pad: Float = 0 }
let buf = dev.makeBuffer(length: w*h*16, options: .storageModeShared)!
for f in only {
  memset(buf.contents(), 0, w*h*16)
  for s in 0..<spp {
    var u = U(res: .init(Float(w), Float(h)), time: Float(f)/Float(frames), spp: Float(spp), idx: Float(s))
    let cb = q.makeCommandBuffer()!, e = cb.makeComputeCommandEncoder()!
    e.setComputePipelineState(pso); e.setBuffer(buf, offset: 0, index: 0); e.setBytes(&u, length: MemoryLayout<U>.stride, index: 1)
    e.dispatchThreads(MTLSize(width: w, height: h, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
    e.endEncoding(); cb.commit(); cb.waitUntilCompleted()
    if let err = cb.error { print("ERR", err); exit(1) }
  }
  let p = buf.contents().bindMemory(to: SIMD4<Float>.self, capacity: w*h)
  var px = [UInt8](repeating: 255, count: w*h*4)
  for i in 0..<w*h {
    let c = p[i] / Float(spp)
    for k in 0..<3 {
      let g = pow(max(0, min(1, c[k])), 1/2.2) * 255 + Float.random(in: -0.5...0.5)
      px[i*4+k] = UInt8(max(0, min(255, g.rounded())))
    }
  }
  let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  let url = URL(fileURLWithPath: frames == 1 ? out + ".png" : String(format: "%@%04d.png", out, f))
  let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
}
