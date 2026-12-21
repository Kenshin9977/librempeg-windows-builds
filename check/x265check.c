/* CI check of a package: libx265 is there, takes yuv420p10le, opens as HEVC Main 10 and encodes a few frames. */
#include <libavcodec/avcodec.h>
#include <libavutil/pixdesc.h>
#include <stdio.h>
#include <string.h>

int main(void)
{
    const AVCodec *enc = avcodec_find_encoder_by_name("libx265");
    if (!enc) { printf("no libx265\n"); return 1; }
    const void *list = NULL;
    int n = 0, has10 = 0;
    if (avcodec_get_supported_config(NULL, enc, AV_CODEC_CONFIG_PIX_FORMAT, 0, &list, &n) >= 0 && list)
        for (int i = 0; i < n; i++)
        {
            printf("pix_fmt %s\n", av_get_pix_fmt_name(((const enum AVPixelFormat *)list)[i]));
            if (((const enum AVPixelFormat *)list)[i] == AV_PIX_FMT_YUV420P10LE) has10 = 1;
        }
    if (!has10) { printf("libx265 does not take yuv420p10le\n"); return 1; }
    AVCodecContext *c = avcodec_alloc_context3(enc);
    c->width = 64; c->height = 64; c->pix_fmt = AV_PIX_FMT_YUV420P10LE;
    c->time_base = (AVRational){ 1, 30 }; c->framerate = (AVRational){ 30, 1 };
    c->profile = AV_PROFILE_HEVC_MAIN_10;
    int r = avcodec_open2(c, enc, NULL);
    if (r < 0) { printf("libx265 open failed %d\n", r); return 1; }
    AVFrame *f = av_frame_alloc();
    f->format = c->pix_fmt; f->width = 64; f->height = 64;
    av_frame_get_buffer(f, 0);
    AVPacket *p = av_packet_alloc();
    int packets = 0;
    for (int i = 0; i <= 10; i++)
    {
        if (i < 10)
        {
            av_frame_make_writable(f);
            for (int pl = 0; pl < 3; pl++)
                for (int y = 0; y < (pl ? 32 : 64); y++)
                    for (int x = 0; x < (pl ? 32 : 64); x++)
                        ((unsigned short *)(f->data[pl] + y * f->linesize[pl]))[x] = (unsigned short)((x * 16 + y * 4 + i * 8) & 1023);
            f->pts = i;
            avcodec_send_frame(c, f);
        }
        else avcodec_send_frame(c, NULL);
        while (avcodec_receive_packet(c, p) == 0) { packets++; av_packet_unref(p); }
    }
    printf("libx265 %s: %d packets\n", c->profile == AV_PROFILE_HEVC_MAIN_10 ? "main10" : "?", packets);
    return packets == 10 ? 0 : 1;
}
