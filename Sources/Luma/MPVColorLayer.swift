import AppKit
import QuartzCore
import OpenGL.GL3
import CMPV

/// CA may draw on a render thread. All mutable GL/mpv render state is protected by this lock.
final class MPVGLResources: @unchecked Sendable {
    let pixelFormat: CGLPixelFormatObj
    let context: CGLContextObj
    let floating: Bool
    private let lock = NSRecursiveLock()
    private var renderer: UnsafeMutableRawPointer?
    private var frameFlag: UnsafeMutableRawPointer?
    private var resourcesReleased = false
    /// Number of times CA asked for a frame. Exposed so a test can prove the surface still draws
    /// when it is only marked as needing display (the view no longer forces `displayIfNeeded`).
    private(set) var drawCount = 0
    init?(handle: UnsafeMutableRawPointer, reshapeDolbyVision: Bool) {
        let profile = reshapeDolbyVision ? kCGLOGLPVersion_GL4_Core : kCGLOGLPVersion_3_2_Core
        let base: [CGLPixelFormatAttribute] = [kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(rawValue: UInt32(profile.rawValue)), kCGLPFAAccelerated]
        func choose(_ float: Bool) -> CGLPixelFormatObj? {
            var format: CGLPixelFormatObj?; var count: GLint = 0
            var attributes = base + (float ? [kCGLPFAColorSize, CGLPixelFormatAttribute(rawValue: 64), kCGLPFAColorFloat, kCGLPFAAlphaSize, CGLPixelFormatAttribute(rawValue: 16)] : [kCGLPFAColorSize, CGLPixelFormatAttribute(rawValue: 24), kCGLPFAAlphaSize, CGLPixelFormatAttribute(rawValue: 8)])
            attributes.append(CGLPixelFormatAttribute(rawValue: 0))
            guard CGLChoosePixelFormat(attributes, &format, &count) == kCGLNoError else { return nil }
            return format
        }
        // Prefer the 16-bit float surface for HDR/EDR, but fall back to 8-bit when either the pixel
        // format or its context is unavailable instead of failing to render at all.
        var chosenFormat: CGLPixelFormatObj?
        var chosenContext: CGLContextObj?
        var isFloating = false
        for wantsFloat in [true, false] {
            guard let candidate = choose(wantsFloat) else { continue }
            var created: CGLContextObj?
            if CGLCreateContext(candidate, nil, &created) == kCGLNoError, let created {
                chosenFormat = candidate; chosenContext = created; isFloating = wantsFloat; break
            }
            CGLDestroyPixelFormat(candidate)
        }
        guard let format = chosenFormat, let created = chosenContext else { return nil }
        pixelFormat = format; context = created; floating = isFloating
        let previous = CGLGetCurrentContext(); CGLSetCurrentContext(created)
        renderer = luma_render_create(handle, reshapeDolbyVision ? 1 : 0)
        if let renderer, let flag = luma_frame_flag_create() {
            luma_render_watch(renderer, flag); frameFlag = flag
        }
        CGLSetCurrentContext(previous)
        guard renderer != nil else {
            CGLDestroyContext(created); CGLDestroyPixelFormat(format); resourcesReleased = true
            return nil
        }
    }
    func draw() {
        lock.lock(); defer { lock.unlock() }
        guard let renderer else { return }
        drawCount += 1
        CGLLockContext(context); defer { CGLUnlockContext(context) }
        let previous = CGLGetCurrentContext(); CGLSetCurrentContext(context); defer { CGLSetCurrentContext(previous) }
        var framebuffer: GLint = 0
        var viewport: [GLint] = [0, 0, 0, 0]
        glGetIntegerv(GLenum(GL_DRAW_FRAMEBUFFER_BINDING), &framebuffer)
        glGetIntegerv(GLenum(GL_VIEWPORT), &viewport)
        guard viewport[2] > 0, viewport[3] > 0 else { return }
        _ = luma_render(renderer, viewport[2], viewport[3], floating ? 1 : 0, framebuffer)
        glFlush()
    }
    /// Whether mpv says a new frame is waiting. Reads an atomic flag raised by mpv's update callback,
    /// so it is safe from the main thread; rendering a 4K surface on every display refresh would
    /// otherwise cost a full-screen GPU pass per vsync on 24 fps content.
    /// Must stay on the main thread: the flag pointer is freed by `shutdown()` without the lock,
    /// because only the view (main thread) calls either of them.
    func hasNewFrame() -> Bool {
        guard let frameFlag else { return true }
        return luma_frame_flag_take(frameFlag) != 0
    }
    func shutdown() {
        lock.lock(); defer { lock.unlock() }
        guard let renderer else { return }
        CGLLockContext(context); defer { CGLUnlockContext(context) }
        let previous = CGLGetCurrentContext(); CGLSetCurrentContext(context)
        luma_render_free(renderer); self.renderer = nil
        if let frameFlag { luma_frame_flag_free(frameFlag); self.frameFlag = nil }
        CGLSetCurrentContext(previous)
    }
    deinit {
        if !resourcesReleased { shutdown(); CGLDestroyContext(context); CGLDestroyPixelFormat(pixelFormat) }
    }
}

final class MPVColorLayer: CAOpenGLLayer, @unchecked Sendable {
    let resources: MPVGLResources?
    init(resources: MPVGLResources) {
        self.resources = resources
        super.init()
        isAsynchronous = false
        contentsFormat = resources.floating ? .RGBA16Float : .RGBA8Uint
        backgroundColor = CGColor(gray: 0, alpha: 1)
    }
    override init(layer: Any) {
        resources = (layer as? MPVColorLayer)?.resources
        super.init(layer: layer)
        if let previous = layer as? MPVColorLayer {
            contentsFormat = previous.contentsFormat
            colorspace = previous.colorspace
            wantsExtendedDynamicRangeContent = previous.wantsExtendedDynamicRangeContent
            contentsScale = previous.contentsScale
            isAsynchronous = false
        }
    }
    required init?(coder: NSCoder) { nil }
    override func copyCGLPixelFormat(forDisplayMask mask: UInt32) -> CGLPixelFormatObj {
        guard let resources else { return super.copyCGLPixelFormat(forDisplayMask: mask) }
        return CGLRetainPixelFormat(resources.pixelFormat)
    }
    override func copyCGLContext(forPixelFormat pf: CGLPixelFormatObj) -> CGLContextObj {
        guard let resources else { return super.copyCGLContext(forPixelFormat: pf) }
        return CGLRetainContext(resources.context)
    }
    override func draw(inCGLContext ctx: CGLContextObj, pixelFormat pf: CGLPixelFormatObj, forLayerTime t: CFTimeInterval, displayTime ts: UnsafePointer<CVTimeStamp>?) {
        resources?.draw()
    }
    func hasNewFrame() -> Bool { resources?.hasNewFrame() ?? true }
}
