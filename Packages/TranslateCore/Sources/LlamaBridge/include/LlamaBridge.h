#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Thread-safe in-process llama.cpp Metal inference bridge tuned for single-sentence
/// Hy-MT3 1.8B translation on iOS / iPadOS / macOS with deterministic background unload.
@interface TMLlamaBridge : NSObject

@property (nonatomic, readonly) BOOL isLoaded;
@property (nonatomic, readonly, copy, nullable) NSString *loadedModelPath;
@property (nonatomic, readonly) uint64_t modelFileBytes;

/// Loads a GGUF model with a bounded single-sentence context (default nCtx = 768)
/// and Q8_0 KV cache to keep iOS Jetsam footprint low (~1.3-1.5 GB for Hy-MT3 1.8B Q4_K_M).
- (BOOL)loadModelAtPath:(NSString *)path
                   nCtx:(uint32_t)nCtx
                  error:(NSError * _Nullable * _Nullable)error;

/// Cooperatively cancels any active decode step, waits for the lock, and releases
/// both the Metal context and mapped model weights immediately.
- (void)unload;

/// Signals any active inference loop to stop cleanly before the next token step.
- (void)cancelActiveInference;

/// Cancels active inference ONLY if it matches the given tag (1 = translation, 2 = Q&A chat),
/// preventing live translation preview cancellations from aborting an active AI Q&A response.
- (void)cancelInferenceWithTag:(NSInteger)tag;

/// Runs synchronous inference using the specified chat template:
/// templateStyle: 0 = Hy-MT3 Hunyuan template, 1 = Qwen3.5 ChatML (non-thinking) template.
/// Call from a background queue / Swift actor.
- (nullable NSString *)translateWithSystemPrompt:(NSString *)systemPrompt
                                        userText:(NSString *)userText
                                       maxTokens:(int32_t)maxTokens
                                      requestTag:(NSInteger)requestTag
                                   templateStyle:(NSInteger)templateStyle
                                         onToken:(void (^ _Nullable)(NSString *chunk))onToken
                                           error:(NSError * _Nullable * _Nullable)error;

/// Runs multimodal vision-language inference (e.g. Qwen3.5-2B / Qwen3.5-0.8B with mmproj-F16.gguf)
/// using libmtmd, releasing the vision projector immediately after image encoding to protect iOS RAM.
- (nullable NSString *)generateVisionWithSystemPrompt:(NSString *)systemPrompt
                                             userText:(NSString *)userText
                                            imageData:(NSData *)imageData
                                           mmprojPath:(NSString *)mmprojPath
                                            maxTokens:(int32_t)maxTokens
                                           requestTag:(NSInteger)requestTag
                                        templateStyle:(NSInteger)templateStyle
                                              onToken:(void (^ _Nullable)(NSString *chunk))onToken
                                                error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
