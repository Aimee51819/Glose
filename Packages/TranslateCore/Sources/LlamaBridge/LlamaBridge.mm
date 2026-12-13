#import "LlamaBridge.h"
#import <TargetConditionals.h>
#include <llama/llama.h>
#include <llama/mtmd.h>
#include <llama/mtmd-helper.h>

#include <algorithm>
#include <atomic>
#include <cstring>
#include <mutex>
#include <string>
#include <vector>

static NSString * const TMLlamaErrorDomain = @"local.translateme.llama";

static void TMLlamaQuietLog(enum ggml_log_level level, const char * text, void * user_data) {
    (void)user_data;
#if DEBUG
    if (level == GGML_LOG_LEVEL_ERROR && text != nullptr) {
        fprintf(stderr, "[TranslateMe][llama] %s", text);
    }
#else
    (void)level;
    (void)text;
#endif
}

static size_t TMValidUTF8PrefixLength(const std::string & s) {
    const unsigned char * data = reinterpret_cast<const unsigned char *>(s.data());
    const size_t len = s.size();
    size_t i = 0;
    while (i < len) {
        unsigned char c = data[i];
        size_t need = 0;
        if ((c & 0x80) == 0x00) {
            need = 1;
        } else if ((c & 0xE0) == 0xC0) {
            need = 2;
        } else if ((c & 0xF0) == 0xE0) {
            need = 3;
        } else if ((c & 0xF8) == 0xF0) {
            need = 4;
        } else {
            // Invalid leading byte; skip one byte so we never stall.
            i += 1;
            continue;
        }
        if (i + need > len) {
            break; // Incomplete multi-byte character at tail; wait for next token.
        }
        i += need;
    }
    return i;
}

static std::string TMStripModelStopTokens(std::string text) {
    static const char * kStops[] = {
        "<｜hy_place▁holder▁no▁2｜>",
        "<｜hy_end▁of▁sentence｜>",
        "<｜hy_EOT｜>",
        "<|im_end|>",
        "<|endoftext|>",
    };
    for (const char * stop : kStops) {
        size_t pos = text.find(stop);
        if (pos != std::string::npos) {
            text.erase(pos);
        }
    }
    return text;
}

static bool TMContainsModelStopToken(const std::string & text) {
    return text.find("<｜hy_place▁holder▁no▁2｜>") != std::string::npos
        || text.find("<｜hy_end▁of▁sentence｜>") != std::string::npos
        || text.find("<｜hy_EOT｜>") != std::string::npos
        || text.find("<|im_end|>") != std::string::npos
        || text.find("<|endoftext|>") != std::string::npos;
}

@implementation TMLlamaBridge {
    std::mutex _mutex;
    std::atomic<bool> _cancelled;
    std::atomic<NSInteger> _activeTag;
    llama_model * _model;
    llama_context * _ctx;
    NSString * _loadedPath;
    uint64_t _modelBytes;
}

/// Initializes the llama/ggml backends once, lazily, on the calling (background inference) thread.
/// This used to run in +initialize — i.e. on the main thread the first time the class was touched, during
/// app launch. On a fresh install ggml compiles its Metal shader library there (minutes of CPU, no cache yet),
/// so the launch watchdog killed the app (0x8BADF00D) before the first frame appeared.
static void TMEnsureLlamaBackend(void) {
    static std::once_flag once;
    std::call_once(once, [] {
        llama_log_set(TMLlamaQuietLog, nullptr);
        llama_backend_init();
    });
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _cancelled.store(false);
        _activeTag.store(0);
        _model = nullptr;
        _ctx = nullptr;
        _loadedPath = nil;
        _modelBytes = 0;
    }
    return self;
}

- (void)dealloc {
    [self unload];
}

- (BOOL)isLoaded {
    std::lock_guard<std::mutex> lock(_mutex);
    return _model != nullptr && _ctx != nullptr;
}

- (NSString *)loadedModelPath {
    std::lock_guard<std::mutex> lock(_mutex);
    return [_loadedPath copy];
}

- (uint64_t)modelFileBytes {
    std::lock_guard<std::mutex> lock(_mutex);
    return _modelBytes;
}

- (void)cancelActiveInference {
    _cancelled.store(true);
}

- (void)cancelInferenceWithTag:(NSInteger)tag {
    if (_activeTag.load() == tag) {
        _cancelled.store(true);
    }
}

- (void)unloadLocked {
    if (_ctx != nullptr) {
        llama_free(_ctx);
        _ctx = nullptr;
    }
    if (_model != nullptr) {
        llama_model_free(_model);
        _model = nullptr;
    }
    _loadedPath = nil;
    _modelBytes = 0;
}

- (void)unload {
    _cancelled.store(true);
    std::lock_guard<std::mutex> lock(_mutex);
    [self unloadLocked];
}

- (BOOL)loadModelAtPath:(NSString *)path
                   nCtx:(uint32_t)nCtx
                  error:(NSError * _Nullable * _Nullable)error {
    _cancelled.store(true);
    std::lock_guard<std::mutex> lock(_mutex);
    _cancelled.store(false);
    TMEnsureLlamaBackend();

    uint32_t boundedCtx = std::max<uint32_t>(512, std::min<uint32_t>(2048, nCtx == 0 ? 2048 : nCtx));
    if (_model != nullptr && _ctx != nullptr && [_loadedPath isEqualToString:path] && llama_n_ctx(_ctx) >= boundedCtx) {
        return YES;
    }

    [self unloadLocked];

    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1001
                                     userInfo:@{NSLocalizedDescriptionKey: @"Hy-MT3 model file not found on disk."}];
        }
        return NO;
    }

    llama_model_params mparams = llama_model_default_params();
#if TARGET_OS_SIMULATOR
    // Metal compute on iOS Simulator is unsupported for ggml-metal shaders; fall back to CPU.
    mparams.n_gpu_layers = 0;
#else
    mparams.n_gpu_layers = 99;
#endif

    llama_model * model = llama_model_load_from_file([path fileSystemRepresentation], mparams);
    if (model == nullptr) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1002
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to load Hy-MT3 GGUF model."}];
        }
        return NO;
    }

    llama_context_params cparams = llama_context_default_params();
    cparams.n_ctx = boundedCtx;
    cparams.n_batch = std::min<uint32_t>(256, boundedCtx);
    cparams.n_ubatch = cparams.n_batch;
    int cores = (int)[NSProcessInfo processInfo].activeProcessorCount;
    int threads = std::max(2, std::min(6, cores));
    cparams.n_threads = threads;
    cparams.n_threads_batch = threads;
    cparams.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_AUTO;
    cparams.type_k = GGML_TYPE_Q8_0;
    cparams.type_v = GGML_TYPE_Q8_0;
    cparams.no_perf = true;

    llama_context * ctx = llama_init_from_model(model, cparams);
    if (ctx == nullptr) {
        llama_model_free(model);
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1003
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to allocate Metal inference context for Hy-MT3."}];
        }
        return NO;
    }

    _model = model;
    _ctx = ctx;
    _loadedPath = [path copy];
    _modelBytes = llama_model_size(model);
    return YES;
}

- (nullable NSString *)translateWithSystemPrompt:(NSString *)systemPrompt
                                        userText:(NSString *)userText
                                       maxTokens:(int32_t)maxTokens
                                      requestTag:(NSInteger)requestTag
                                   templateStyle:(NSInteger)templateStyle
                                         onToken:(void (^ _Nullable)(NSString *chunk))onToken
                                           error:(NSError * _Nullable * _Nullable)error {
    std::lock_guard<std::mutex> lock(_mutex);
    if (_model == nullptr || _ctx == nullptr) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1004
                                     userInfo:@{NSLocalizedDescriptionKey: @"Local AI model is not loaded."}];
        }
        return nil;
    }

    _activeTag.store(requestTag);
    _cancelled.store(false);

    struct TagReset {
        std::atomic<NSInteger> & tag;
        ~TagReset() { tag.store(0); }
    } tagGuard{_activeTag};

    // Clear KV cache completely between requests so memory stays flat forever.
    llama_memory_clear(llama_get_memory(_ctx), true);

    const llama_vocab * vocab = llama_model_get_vocab(_model);

    // Build exact model-specific chat template in 3 segments so long user prompts
    // cleanly trim from the front while preserving BOTH the system header and the tail question!
    std::string prefix;
    std::string suffix;
    if (templateStyle == 1) {
        // Official Qwen3.5 ChatML template with non-thinking prefill for instant low-latency output.
        prefix = "<|im_start|>system\n";
        prefix += [systemPrompt UTF8String] ?: "";
        prefix += "<|im_end|>\n<|im_start|>user\n";
        suffix = "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n";
    } else {
        // Exact Hy-MT3 GGUF chat_template format.
        prefix = "<｜hy_begin▁of▁sentence｜>";
        prefix += [systemPrompt UTF8String] ?: "";
        prefix += "<｜hy_place▁holder▁no▁3｜><｜hy_User｜>";
        suffix = "<｜hy_Assistant｜>";
    }

    std::string userStr = [userText UTF8String] ?: "";

    auto tokenizeSegment = [&](const std::string & s) -> std::vector<llama_token> {
        if (s.empty()) return {};
        int32_t need = -llama_tokenize(vocab, s.c_str(), (int32_t)s.size(), nullptr, 0, false, true);
        if (need <= 0) return {};
        std::vector<llama_token> out((size_t)need);
        int32_t got = llama_tokenize(vocab, s.c_str(), (int32_t)s.size(), out.data(), need, false, true);
        if (got <= 0) return {};
        out.resize((size_t)got);
        return out;
    };

    std::vector<llama_token> prefixTokens = tokenizeSegment(prefix);
    std::vector<llama_token> userTokens = tokenizeSegment(userStr);
    std::vector<llama_token> suffixTokens = tokenizeSegment(suffix);

    const uint32_t nCtx = llama_n_ctx(_ctx);
    const int32_t safeMaxTokens = std::max<int32_t>(32, std::min<int32_t>(768, maxTokens));
    const size_t minGenBudget = (requestTag == 2) ? 256 : 128;
    const size_t maxPromptTokens = (nCtx > minGenBudget + 16) ? (size_t)(nCtx - minGenBudget) : (size_t)(nCtx / 2);

    if (prefixTokens.size() > maxPromptTokens / 2) {
        prefixTokens.resize(maxPromptTokens / 2);
    }
    size_t remainingForUser = (maxPromptTokens > prefixTokens.size() + suffixTokens.size())
        ? (maxPromptTokens - prefixTokens.size() - suffixTokens.size())
        : 64;
    if (userTokens.size() > remainingForUser) {
        // Keep the tail (most recent transcript + active user question/task).
        userTokens.erase(userTokens.begin(), userTokens.begin() + (userTokens.size() - remainingForUser));
    }

    std::vector<llama_token> tokens;
    tokens.reserve(prefixTokens.size() + userTokens.size() + suffixTokens.size());
    tokens.insert(tokens.end(), prefixTokens.begin(), prefixTokens.end());
    tokens.insert(tokens.end(), userTokens.begin(), userTokens.end());
    tokens.insert(tokens.end(), suffixTokens.begin(), suffixTokens.end());

    if (tokens.empty()) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1005
                                     userInfo:@{NSLocalizedDescriptionKey: @"Tokenization returned empty tokens."}];
        }
        return nil;
    }

    llama_batch_ext * batch = llama_batch_ext_init(_ctx);
    if (batch == nullptr) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1007
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to allocate llama batch."}];
        }
        return nil;
    }

    const uint32_t nBatch = llama_n_batch(_ctx);
    llama_pos curPos = 0;

    // Prefill prompt in chunks of nBatch.
    for (size_t offset = 0; offset < tokens.size(); offset += nBatch) {
        if (_cancelled.load()) {
            llama_batch_ext_free(batch);
            if (error) {
                *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil];
            }
            return nil;
        }
        llama_batch_ext_clear(batch);
        size_t chunkEnd = std::min(tokens.size(), offset + nBatch);
        for (size_t i = offset; i < chunkEnd; ++i) {
            int32_t idx = llama_batch_ext_add_token(batch, 0, tokens[i]);
            llama_pos pos = curPos++;
            llama_batch_ext_set_pos(batch, idx, &pos);
            bool wantLogits = (i + 1 == tokens.size());
            llama_batch_ext_set_output_logits(batch, idx, wantLogits);
        }
        if (llama_process(_ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
            llama_batch_ext_free(batch);
            if (error) {
                *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                             code:1008
                                         userInfo:@{NSLocalizedDescriptionKey: @"Hy-MT3 prompt prefill failed."}];
            }
            return nil;
        }
    }

    // Sampling chain: low-temperature deterministic for translation (tag 1), balanced for Q&A chat (tag 2).
    NSString * out = [self runSamplingLoopFromPos:curPos
                                        maxTokens:safeMaxTokens
                                       requestTag:requestTag
                                            batch:batch
                                          onToken:onToken
                                            error:error];
    llama_batch_ext_free(batch);
    return out;
}

- (nullable NSString *)generateVisionWithSystemPrompt:(NSString *)systemPrompt
                                             userText:(NSString *)userText
                                            imageData:(NSData *)imageData
                                           mmprojPath:(NSString *)mmprojPath
                                            maxTokens:(int32_t)maxTokens
                                           requestTag:(NSInteger)requestTag
                                        templateStyle:(NSInteger)templateStyle
                                              onToken:(void (^ _Nullable)(NSString *chunk))onToken
                                                error:(NSError * _Nullable * _Nullable)error {
    std::lock_guard<std::mutex> lock(_mutex);
    if (_model == nullptr || _ctx == nullptr) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1004
                                     userInfo:@{NSLocalizedDescriptionKey: @"Local AI model is not loaded."}];
        }
        return nil;
    }
    if (![[NSFileManager defaultManager] fileExistsAtPath:mmprojPath]) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1010
                                     userInfo:@{NSLocalizedDescriptionKey: @"Vision projector (mmproj) file not found."}];
        }
        return nil;
    }

    _activeTag.store(requestTag);
    _cancelled.store(false);

    struct TagReset {
        std::atomic<NSInteger> & tag;
        ~TagReset() { tag.store(0); }
    } tagGuard{_activeTag};

    llama_memory_clear(llama_get_memory(_ctx), true);

    mtmd_context_params mparams = mtmd_context_params_default();
#if TARGET_OS_SIMULATOR
    mparams.use_gpu = false;
#else
    mparams.use_gpu = true;
#endif
    int cores = (int)[NSProcessInfo processInfo].activeProcessorCount;
    mparams.n_threads = std::max(2, std::min(6, cores));
    mparams.warmup = false;
    mparams.print_timings = false;
    mparams.image_max_tokens = 384;
    mparams.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_AUTO;

    mtmd_context * mtmdCtx = mtmd_init_from_file([mmprojPath fileSystemRepresentation], _model, mparams);
    if (mtmdCtx == nullptr) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1011
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to initialize vision encoder (mmproj)."}];
        }
        return nil;
    }

    struct MtmdGuard {
        mtmd_context * ptr;
        ~MtmdGuard() { if (ptr) mtmd_free(ptr); }
    } mtmdGuard{mtmdCtx};

    if (!mtmd_support_vision(mtmdCtx)) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1012
                                     userInfo:@{NSLocalizedDescriptionKey: @"Loaded projector does not support vision input."}];
        }
        return nil;
    }

    struct mtmd_helper_init_opt helperOpt = mtmd_helper_init_opt_default();
    struct mtmd_helper_bitmap_wrapper bmpWrap = mtmd_helper_bitmap_init_from_buf(
        mtmdCtx,
        static_cast<const unsigned char *>(imageData.bytes),
        imageData.length,
        false,
        helperOpt
    );
    if (bmpWrap.bitmap == nullptr) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1013
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to decode attached image."}];
        }
        return nil;
    }
    struct BitmapGuard {
        mtmd_bitmap * ptr;
        ~BitmapGuard() { if (ptr) mtmd_bitmap_free(ptr); }
    } bmpGuard{bmpWrap.bitmap};

    const char * marker = mtmd_get_marker(mtmdCtx);
    std::string markerStr = marker ? marker : mtmd_default_marker();
    std::string sysStr = [systemPrompt UTF8String] ?: "";
    std::string usrStr = [userText UTF8String] ?: "";
    if (usrStr.size() > 1400) {
        usrStr = usrStr.substr(usrStr.size() - 1400);
    }

    std::string prompt;
    if (templateStyle == 1) {
        prompt = "<|im_start|>system\n" + sysStr + "<|im_end|>\n<|im_start|>user\n" + markerStr + "\n" + usrStr + "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n";
    } else {
        prompt = sysStr + "\n" + markerStr + "\n" + usrStr;
    }

    mtmd_input_chunks * chunks = mtmd_input_chunks_init();
    struct ChunksGuard {
        mtmd_input_chunks * ptr;
        ~ChunksGuard() { if (ptr) mtmd_input_chunks_free(ptr); }
    } chunksGuard{chunks};

    mtmd_input_text inputText;
    inputText.text = prompt.c_str();
    inputText.text_len = prompt.size();
    inputText.add_special = false;
    inputText.parse_special = true;

    const mtmd_bitmap * bitmaps[1] = { bmpWrap.bitmap };
    int32_t tokRes = mtmd_tokenize(mtmdCtx, chunks, &inputText, bitmaps, 1);
    if (tokRes != 0) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1014
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to tokenize multimodal vision prompt."}];
        }
        return nil;
    }

    if (_cancelled.load()) {
        if (error) {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil];
        }
        return nil;
    }

    llama_pos curPos = 0;
    const int32_t nBatch = (int32_t)llama_n_batch(_ctx);
    int32_t evalRes = mtmd_helper_eval_chunks(mtmdCtx, _ctx, chunks, 0, 0, nBatch, true, &curPos);
    // Vision embeddings are now written into KV cache; free vision encoder immediately to keep iOS memory low!
    mtmd_free(mtmdGuard.ptr);
    mtmdGuard.ptr = nullptr;

    if (evalRes != 0) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1015
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to encode image with local vision model."}];
        }
        return nil;
    }

    llama_batch_ext * batch = llama_batch_ext_init(_ctx);
    if (batch == nullptr) {
        if (error) {
            *error = [NSError errorWithDomain:TMLlamaErrorDomain
                                         code:1007
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to allocate llama batch."}];
        }
        return nil;
    }

    const int32_t safeMaxTokens = std::max<int32_t>(32, std::min<int32_t>(768, maxTokens));
    NSString * out = [self runSamplingLoopFromPos:curPos
                                        maxTokens:safeMaxTokens
                                       requestTag:requestTag
                                            batch:batch
                                          onToken:onToken
                                            error:error];
    llama_batch_ext_free(batch);
    return out;
}

- (nullable NSString *)runSamplingLoopFromPos:(llama_pos)curPos
                                    maxTokens:(int32_t)safeMaxTokens
                                   requestTag:(NSInteger)requestTag
                                        batch:(llama_batch_ext *)batch
                                      onToken:(void (^ _Nullable)(NSString *chunk))onToken
                                        error:(NSError * _Nullable * _Nullable)error {
    const llama_vocab * vocab = llama_model_get_vocab(_model);
    const uint32_t nCtx = llama_n_ctx(_ctx);

    auto sparams = llama_sampler_chain_default_params();
    llama_sampler * sampler = llama_sampler_chain_init(sparams);
    float repeatPenalty = (requestTag == 2) ? 1.12f : 1.05f;
    float temperature = (requestTag == 2) ? 0.55f : 0.2f;
    llama_sampler_chain_add(sampler, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 64, repeatPenalty, 0.0f, 0.0f));
    llama_sampler_chain_add(sampler, llama_sampler_init_top_k(requestTag == 2 ? 40 : 20));
    llama_sampler_chain_add(sampler, llama_sampler_init_top_p(requestTag == 2 ? 0.9f : 0.8f, 1));
    llama_sampler_chain_add(sampler, llama_sampler_init_temp(temperature));
    llama_sampler_chain_add(sampler, llama_sampler_init_dist(LLAMA_DEFAULT_SEED));

    std::string fullOutput;
    std::string pendingUTF8;
    char pieceBuf[256];

    int32_t remaining = (nCtx > (uint32_t)curPos + 1) ? (int32_t)(nCtx - (uint32_t)curPos - 1) : 0;
    int32_t maxGen = std::min<int32_t>(safeMaxTokens, remaining);
    for (int32_t step = 0; step < maxGen; ++step) {
        if (_cancelled.load()) {
            llama_sampler_free(sampler);
            if (error) {
                *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil];
            }
            return nil;
        }

        llama_token token = llama_sampler_sample(sampler, _ctx, -1);
        if (llama_vocab_is_eog(vocab, token)) {
            break;
        }

        int32_t nPiece = llama_token_to_piece(vocab, token, pieceBuf, (int32_t)sizeof(pieceBuf), 0, true);
        if (nPiece < 0) {
            std::vector<char> largeBuf((size_t)(-nPiece));
            nPiece = llama_token_to_piece(vocab, token, largeBuf.data(), (int32_t)largeBuf.size(), 0, true);
            if (nPiece > 0) {
                fullOutput.append(largeBuf.data(), (size_t)nPiece);
                pendingUTF8.append(largeBuf.data(), (size_t)nPiece);
            }
        } else if (nPiece > 0) {
            fullOutput.append(pieceBuf, (size_t)nPiece);
            pendingUTF8.append(pieceBuf, (size_t)nPiece);
        }

        if (TMContainsModelStopToken(fullOutput)) {
            break;
        }

        if (onToken != nil && !pendingUTF8.empty()) {
            size_t validLen = TMValidUTF8PrefixLength(pendingUTF8);
            if (validLen > 0) {
                std::string chunk = pendingUTF8.substr(0, validLen);
                pendingUTF8.erase(0, validLen);
                if (chunk.find("<｜hy_") == std::string::npos
                    && chunk.find("<|im_") == std::string::npos
                    && chunk.find("<|endoftext|>") == std::string::npos) {
                    NSString * nsChunk = [[NSString alloc] initWithBytes:chunk.data()
                                                                  length:chunk.size()
                                                                encoding:NSUTF8StringEncoding];
                    if (nsChunk.length > 0) {
                        onToken(nsChunk);
                    }
                }
            }
        }

        llama_batch_ext_clear(batch);
        int32_t idx = llama_batch_ext_add_token(batch, 0, token);
        llama_pos pos = curPos++;
        llama_batch_ext_set_pos(batch, idx, &pos);
        llama_batch_ext_set_output_logits(batch, idx, true);
        if (llama_process(_ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
            break;
        }
    }

    llama_sampler_free(sampler);

    std::string cleaned = TMStripModelStopTokens(fullOutput);
    NSString * result = [[NSString alloc] initWithBytes:cleaned.data()
                                                 length:cleaned.size()
                                               encoding:NSUTF8StringEncoding];
    return result ? [result stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
}

@end
