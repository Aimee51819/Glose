#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface TMLlamaBridge : NSObject

@property (nonatomic, readonly) BOOL isLoaded;
@property (nonatomic, readonly, copy, nullable) NSString *loadedModelPath;
@property (nonatomic, readonly) uint64_t modelFileBytes;

- (BOOL)loadModelAtPath:(NSString *)path
                   nCtx:(uint32_t)nCtx
                  error:(NSError * _Nullable * _Nullable)error;

- (void)unload;

- (void)cancelActiveInference;

- (void)cancelInferenceWithTag:(NSInteger)tag;

- (nullable NSString *)translateWithSystemPrompt:(NSString *)systemPrompt
                                        userText:(NSString *)userText
                                       maxTokens:(int32_t)maxTokens
                                      requestTag:(NSInteger)requestTag
                                   templateStyle:(NSInteger)templateStyle
                                         onToken:(void (^ _Nullable)(NSString *chunk))onToken
                                           error:(NSError * _Nullable * _Nullable)error;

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
