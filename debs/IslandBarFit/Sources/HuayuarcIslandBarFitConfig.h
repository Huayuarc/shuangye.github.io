#pragma once

#import <Foundation/Foundation.h>

@interface HuayuarcIslandBarFitConfig : NSObject
+ (instancetype)huayuarc_islandbarfit_shared;
- (BOOL)huayuarc_islandbarfit_isEnabled;
- (id)huayuarc_islandbarfit_valueForKey:(NSString *)key defaultValue:(id)defaultValue;
- (void)huayuarc_islandbarfit_reload;
@end
