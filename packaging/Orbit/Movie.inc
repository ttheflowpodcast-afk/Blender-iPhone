// Bounded output. Blender writes one PNG at a time on its main event loop.
static AVAssetWriter *writer;
static AVAssetWriterInput *video;
static AVAssetWriterInputPixelBufferAdaptor *pixels;
static int width,height;
API int movie_open(const char *path,int w,int h){
    width=w;height=h;
    writer=[[AVAssetWriter alloc]initWithURL:[NSURL fileURLWithPath:[NSString stringWithUTF8String:path]]
                                   fileType:AVFileTypeMPEG4 error:0];
    video=[AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:
            @{AVVideoCodecKey:AVVideoCodecTypeH264,AVVideoWidthKey:@(w),AVVideoHeightKey:@(h)}];
    pixels=[AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:video sourcePixelBufferAttributes:nil];
    if(!pixels||![writer canAddInput:video])return 0;
    [writer addInput:video];
    if(![writer startWriting])return 0;
    [writer startSessionAtSourceTime:CMTimeMake(0,60000)];
    return 1;
}
API int movie_frame(const char *path,int pts){
    if(writer.status!=1)return -1;
    if(!video.readyForMoreMediaData)return 0;
    @autoreleasepool{
        UIImage *image=[UIImage imageWithContentsOfFile:[NSString stringWithUTF8String:path]];
        if(!image.CGImage)return -1;
        CVPixelBufferRef buffer=0;
        if(CVPixelBufferCreate(0,width,height,0x42475241,0,&buffer))return -1;
        if(CVPixelBufferLockBaseAddress(buffer,0)){CVPixelBufferRelease(buffer);return -1;}
        CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx=CGBitmapContextCreate(CVPixelBufferGetBaseAddress(buffer),width,height,8,CVPixelBufferGetBytesPerRow(buffer),space,0x2002);
        CGColorSpaceRelease(space);
        if(ctx){CGContextDrawImage(ctx,R(0,0,width,height),image.CGImage);CGContextRelease(ctx);}
        CVPixelBufferUnlockBaseAddress(buffer,0);
        BOOL ok=ctx&&[pixels appendPixelBuffer:buffer withPresentationTime:CMTimeMake(pts,60000)];
        CVPixelBufferRelease(buffer);
        return ok?1:-1;
    }
}
API void movie_finish(int end){
    [video markAsFinished];
    [writer endSessionAtSourceTime:CMTimeMake(end,60000)];
    [writer finishWritingWithCompletionHandler:^{}];
}
API int movie_status(void){return (int)writer.status;}
API void movie_clear(void){
    if(writer.status==1)[writer cancelWriting];
    writer=nil;pixels=nil;video=nil;
}
