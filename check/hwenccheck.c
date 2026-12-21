/* CI check of a package: the GPU encoders (NVENC, AMF) are registered, and the HEVC ones take 10-bit P010.
   The runners have no GPU, so nothing is opened: opening needs the driver's runtime (nvEncodeAPI64.dll, amfrt64.dll). */
#include <libavcodec/avcodec.h>
#include <libavutil/pixdesc.h>
#include <stdio.h>

static int check(const char *name, int need_p010)
{
    const AVCodec *enc = avcodec_find_encoder_by_name(name);
    if (!enc) { printf("%s: missing\n", name); return 1; }
    const void *list = NULL;
    int n = 0, p010 = 0;
    printf("%s (%s):", name, enc->long_name ? enc->long_name : "");
    if (avcodec_get_supported_config(NULL, enc, AV_CODEC_CONFIG_PIX_FORMAT, 0, &list, &n) >= 0 && list)
        for (int i = 0; i < n; i++)
        {
            enum AVPixelFormat f = ((const enum AVPixelFormat *)list)[i];
            printf(" %s", av_get_pix_fmt_name(f));
            if (f == AV_PIX_FMT_P010LE) p010 = 1;
        }
    printf("\n");
    if (need_p010 && !p010) { printf("%s does not take p010le\n", name); return 1; }
    return 0;
}

int main(void)
{
    int bad = 0;
    bad += check("hevc_nvenc", 1);
    bad += check("h264_nvenc", 0);
    bad += check("hevc_amf", 1);
    bad += check("h264_amf", 0);
    printf(bad ? "FAILED\n" : "GPU encoders: OK\n");
    return bad ? 1 : 0;
}
