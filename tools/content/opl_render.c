/* #17 离线工具：固定Nuked-OPL3→48kHz单声道PCM→libvorbis。不得链接进游戏。 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "opl3.h"
#include <vorbis/vorbisenc.h>

static int encode(const char *input, const char *output) {
    FILE *src = fopen(input, "rb"), *dst = fopen(output, "wb");
    if (!src || !dst) return 2;
    vorbis_info info;
    vorbis_comment comment;
    vorbis_dsp_state dsp;
    vorbis_block block;
    ogg_stream_state stream;
    ogg_page page;
    ogg_packet packet, header, comments, books;
    vorbis_info_init(&info);
    if (vorbis_encode_init_vbr(&info, 1, 48000, 0.4f)) return 3;
    vorbis_comment_init(&comment);
    vorbis_comment_add_tag(&comment, "ENCODER", "NewKoukai2 offline M2-A");
    vorbis_analysis_init(&dsp, &info);
    vorbis_block_init(&dsp, &block);
    ogg_stream_init(&stream, 1);
    vorbis_analysis_headerout(&dsp, &comment, &header, &comments, &books);
    ogg_stream_packetin(&stream, &header);
    ogg_stream_packetin(&stream, &comments);
    ogg_stream_packetin(&stream, &books);
    while (ogg_stream_flush(&stream, &page)) {
        fwrite(page.header, 1, page.header_len, dst);
        fwrite(page.body, 1, page.body_len, dst);
    }
    int eof = 0;
    while (!eof) {
        unsigned char pcm[8192];
        size_t bytes = fread(pcm, 1, sizeof(pcm), src);
        if (ferror(src) || bytes % 2) return 4;
        int count = (int)(bytes / 2);
        float **buffer = vorbis_analysis_buffer(&dsp, count ? count : 1);
        for (int i = 0; i < count; i++) {
            int16_t sample = (int16_t)((uint16_t)pcm[2*i] | ((uint16_t)pcm[2*i+1] << 8));
            buffer[0][i] = sample / 32768.0f;
        }
        vorbis_analysis_wrote(&dsp, count);
        eof = !count;
        while (vorbis_analysis_blockout(&dsp, &block) == 1) {
            vorbis_analysis(&block, NULL);
            vorbis_bitrate_addblock(&block);
            while (vorbis_bitrate_flushpacket(&dsp, &packet)) {
                ogg_stream_packetin(&stream, &packet);
                while (ogg_stream_pageout(&stream, &page)) {
                    fwrite(page.header, 1, page.header_len, dst);
                    fwrite(page.body, 1, page.body_len, dst);
                }
            }
        }
    }
    int failed = ferror(dst);
    ogg_stream_clear(&stream);
    vorbis_block_clear(&block);
    vorbis_dsp_clear(&dsp);
    vorbis_comment_clear(&comment);
    vorbis_info_clear(&info);
    fclose(src);
    if (fclose(dst)) failed = 1;
    return failed ? 5 : 0;
}

static int render(const char *input, const char *output) {
    FILE *src = fopen(input, "r"), *dst = fopen(output, "wb");
    if (!src || !dst) return 2;
    unsigned long long frames, next = 0, previous = 0;
    unsigned int reg, value;
    if (fscanf(src, "%llu", &frames) != 1 || frames > 48000ULL * 902) return 3;
    int pending = fscanf(src, "%llu %u %u", &next, &reg, &value);
    opl3_chip chip;
    OPL3_Reset(&chip, 48000);
    unsigned int peak = 0, saturated = 0;
    for (unsigned long long frame = 0; frame < frames; frame++) {
        while (pending == 3 && next <= frame) {
            if (next < previous || reg > 255 || value > 255) return 4;
            OPL3_WriteRegBuffered(&chip, (uint16_t)reg, (uint8_t)value);
            previous = next;
            pending = fscanf(src, "%llu %u %u", &next, &reg, &value);
        }
        int16_t stereo[2];
        OPL3_GenerateResampled(&chip, stereo);
        if (stereo[0] == 32767 || stereo[0] == -32768) saturated++;
        /* OPL2左输出通道；全曲库统一1/2增益，不按单曲归一化。 */
        int16_t mono = (int16_t)(stereo[0] / 2);
        unsigned int magnitude = mono < 0 ? (unsigned int)(-mono) : (unsigned int)mono;
        if (magnitude > peak) peak = magnitude;
        unsigned char bytes[2] = {(unsigned char)((uint16_t)mono & 255), (unsigned char)((uint16_t)mono >> 8)};
        if (fwrite(bytes, 1, 2, dst) != 2) return 5;
    }
    if (pending != EOF || ferror(src)) return 6;
    fclose(src);
    if (fclose(dst)) return 7;
    printf("{\"frames\":%llu,\"peak\":%u,\"saturated_source_samples\":%u}\n", frames, peak, saturated);
    return 0;
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "version")) {
        printf("{\"nuked_commit\":\"765ec962e473aeb767e4cba74ffdc8f588ffbfe8\",\"vorbis\":\"%s\"}\n", vorbis_version_string());
        return 0;
    }
    if (argc != 4) return 1;
    if (!strcmp(argv[1], "render")) return render(argv[2], argv[3]);
    if (!strcmp(argv[1], "encode")) return encode(argv[2], argv[3]);
    return 1;
}
