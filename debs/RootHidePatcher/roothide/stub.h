#ifndef ROOTHIDE_H
#define ROOTHIDE_H

#pragma message("roothide disabled, using stub functions...")

#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wunused-function"
#pragma GCC diagnostic ignored "-Wnullability-completeness"

#include <string.h>
#include <stdio.h>
#include <unistd.h>

#ifdef __cplusplus
#include <string>
#endif

#ifdef __OBJC__
#import <Foundation/NSString.h>
#endif

//stub functions

#ifdef __cplusplus
extern "C" {
#endif

static const char* rootfs_alloc(const char* path) { return path ? strdup(path) : path; }
static const char* jbroot_alloc(const char* path) { return path ? strdup(path) : path; }
static const char* jbrootat_alloc(int fd, const char* path) { return path ? strdup(path) : path; }

static unsigned long long jbrand() { return 0; }

/* rootless 设备：越狱工具链/布局在 /var/jb 下。
   jbroot(path) 若 /var/jb<path> 存在则用它，否则原样返回（如 /var/mobile 这类系统路径）。 */
static const char* jbroot(const char* path) {
    if (!path) return path;
    static char buf[4096];
    snprintf(buf, sizeof(buf), "/var/jb%s", path);
    if (access(buf, F_OK) == 0) return buf;
    return path;
}
/* rootless 下 rootfs 保持恒等：传给脚本的 scriptPath 本来就是 /var/jb/... 真实路径，
   去掉前缀反而会指向不存在的 /Applications/... */
static const char* rootfs(const char* path) { return path; }

#ifdef __OBJC__
static NSString* _Nonnull __attribute__((overloadable)) jbroot(NSString* _Nonnull path) {
    const char* r = jbroot(path.UTF8String);
    return r == path.UTF8String ? path : [NSString stringWithUTF8String:r];
}
static NSString* _Nonnull __attribute__((overloadable)) rootfs(NSString* _Nonnull path) {
    const char* r = rootfs(path.UTF8String);
    return r == path.UTF8String ? path : [NSString stringWithUTF8String:r];
}
#endif

#ifdef __cplusplus
}
#endif

#ifdef __cplusplus
static std::string jbroot(std::string path) { return std::string(jbroot(path.c_str())); }
static std::string rootfs(std::string path) { return std::string(rootfs(path.c_str())); }
#endif

#pragma GCC diagnostic pop

#endif /* ROOTHIDE_H */
