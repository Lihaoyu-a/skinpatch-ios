/**
 * T3网络验证 iOS 弹窗验证组件
 * 官网: https://www.t3yanzheng.com
 *
 * 功能：公告显示、版本号判断、卡密输入登录
 * 依赖: UIKit + T3Verify SDK
 *
 * 使用方法:
 *   T3VerifyDialog *dialog = [[T3VerifyDialog alloc] initWithVerify:verify
 *                                                     localVersion:@"1000"];
 *   dialog.onLoginSuccess = ^(T3LoginResult *result) {
 *       // 验证通过，进入主界面
 *   };
 *   [dialog showInViewController:self];
 */

#import <UIKit/UIKit.h>
#import "T3Verify.h"

NS_ASSUME_NONNULL_BEGIN

typedef void(^T3VerifyLoginSuccessBlock)(T3LoginResult *result, NSString *card, NSString *stateCode);

@interface T3VerifyDialog : NSObject

@property (nonatomic, copy, nullable) T3VerifyLoginSuccessBlock onLoginSuccess;

- (instancetype)initWithVerify:(T3Verify *)verify
                  localVersion:(NSString *)localVersion;

/// 在指定 ViewController 上显示验证弹窗
- (void)showInViewController:(UIViewController *)viewController;

@end

/// Swift 桥接辅助（显式指定 Swift 方法签名，避免 ObjC 名称推断歧义）
@interface T3AuthHelper : NSObject
+ (nullable NSString *)configureRsa:(T3Verify *)verify
                          loginCode:(NSString *)loginCode
                         noticeCode:(NSString *)noticeCode
                        versionCode:(NSString *)versionCode
                      heartbeatCode:(NSString *)heartbeatCode
                             appkey:(NSString *)appkey
                       rsaPublicKey:(NSString *)rsaPublicKey
    NS_SWIFT_NAME(configureRsa(_:loginCode:noticeCode:versionCode:heartbeatCode:appkey:rsaPublicKey:));

+ (T3LoginResult *)login:(T3Verify *)verify
                    kami:(NSString *)kami
                    imei:(NSString *)imei
    NS_SWIFT_NAME(login(_:kami:imei:));

+ (T3Result *)heartbeat:(T3Verify *)verify
                   kami:(NSString *)kami
              statecode:(NSString *)statecode
    NS_SWIFT_NAME(heartbeat(_:kami:statecode:));

+ (void)presentDialog:(T3VerifyDialog *)dialog
     inViewController:(UIViewController *)vc
    NS_SWIFT_NAME(presentDialog(_:in:));
@end

NS_ASSUME_NONNULL_END
