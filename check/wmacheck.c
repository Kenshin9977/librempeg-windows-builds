/* CI check of a package: the WMA decoders and the demuxers that carry WMA sounds (xWMA, WAVE) are registered. */
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <stdio.h>

int main(void)
{
    static const char *const decoders[] = { "wmav1", "wmav2", "wmapro", "wmalossless" };
    static const char *const demuxers[] = { "xwma", "wav" };
    int bad = 0;
    for (int i = 0; i < 4; i++)
        if (!avcodec_find_decoder_by_name(decoders[i])) { printf("decoder %s: missing\n", decoders[i]); bad = 1; }
    for (int i = 0; i < 2; i++)
        if (!av_find_input_format(demuxers[i])) { printf("demuxer %s: missing\n", demuxers[i]); bad = 1; }
    printf(bad ? "FAILED\n" : "WMA: OK\n");
    return bad;
}
