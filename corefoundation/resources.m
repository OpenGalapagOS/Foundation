// SPDX-License-Identifier: Apache-2.0
// What a URL says of the file it names, by the names of its properties.
//
// Every question asks the file system again: nothing is kept but what a program sets for the URL alone. A property
// that needs a service of macOS that is not there yet, such as the kind of a document, is known and has no value.
#include "classes.h"
#include <CoreFoundation/CFURLPriv.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <os/lock.h>
#include <sys/attr.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>
#include <uuid/uuid.h>

extern void *__CFURLResourceInfoPtr(CFURLRef url);
extern void __CFURLSetResourceInfoPtr(CFURLRef url, void *info);

#pragma mark Errors

static CFIndex code_of(int number, bool reads) {
    // The codes are those of FoundationErrors.h.
    switch (number) {
    case ENOENT:
    case ENOTDIR: return reads ? 260 : 4;
    case EPERM:
    case EACCES: return reads ? 257 : 513;
    case ENAMETOOLONG:
    case EILSEQ: return reads ? 258 : 514;
    case EFBIG: return reads ? 263 : 512;
    case EEXIST: return reads ? 256 : 516;
    case ENOSPC:
    case EDQUOT: return reads ? 256 : 640;
    case EROFS: return reads ? 256 : 642;
    }
    return reads ? 256 : 512;
}
// The error for the number that a call of the kernel left in `errno`. Foundation uses it too.
CF_EXPORT CFErrorRef _CFFileErrorCreate(int number, bool reads, CFDictionaryRef more) {
    CFMutableDictionaryRef info =
        more ? CFDictionaryCreateMutableCopy(NULL, 0, more)
             : CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (number) {
        CFErrorRef under = CFErrorCreate(NULL, kCFErrorDomainPOSIX, number, NULL);
        CFDictionarySetValue(info, kCFErrorUnderlyingErrorKey, under);
        CFRelease(under);
    }
    CFErrorRef error = CFErrorCreate(NULL, kCFErrorDomainCocoa, code_of(number, reads), info);
    CFRelease(info);
    return error;
}

#pragma mark Names

#define FILES(KEY) \
    KEY(NameKey) KEY(LocalizedNameKey) KEY(IsRegularFileKey) KEY(IsDirectoryKey) KEY(IsSymbolicLinkKey) \
    KEY(IsVolumeKey) KEY(IsPackageKey) KEY(IsApplicationKey) KEY(IsSystemImmutableKey) KEY(IsUserImmutableKey) \
    KEY(IsHiddenKey) KEY(HasHiddenExtensionKey) KEY(CreationDateKey) KEY(ContentAccessDateKey) \
    KEY(ContentModificationDateKey) KEY(AttributeModificationDateKey) KEY(LinkCountKey) KEY(ParentDirectoryURLKey) \
    KEY(VolumeURLKey) KEY(TypeIdentifierKey) KEY(LabelNumberKey) KEY(FileResourceIdentifierKey) \
    KEY(VolumeIdentifierKey) KEY(PreferredIOBlockSizeKey) KEY(IsReadableKey) KEY(IsWritableKey) KEY(IsExecutableKey) \
    KEY(IsExcludedFromBackupKey) KEY(PathKey) KEY(CanonicalPathKey) KEY(IsMountTriggerKey) KEY(FileResourceTypeKey) \
    KEY(FileSizeKey) KEY(FileAllocatedSizeKey) KEY(TotalFileSizeKey) KEY(TotalFileAllocatedSizeKey) \
    KEY(IsAliasFileKey) KEY(IsSparseKey) KEY(MayHaveExtendedAttributesKey) KEY(IsPurgeableKey) \
    KEY(IsUbiquitousItemKey)
#define VOLUMES(KEY) \
    KEY(VolumeNameKey) KEY(VolumeLocalizedNameKey) KEY(VolumeLocalizedFormatDescriptionKey) \
    KEY(VolumeTotalCapacityKey) KEY(VolumeAvailableCapacityKey) KEY(VolumeAvailableCapacityForImportantUsageKey) \
    KEY(VolumeAvailableCapacityForOpportunisticUsageKey) KEY(VolumeResourceCountKey) KEY(VolumeIsReadOnlyKey) \
    KEY(VolumeIsBrowsableKey) KEY(VolumeIsLocalKey) KEY(VolumeIsAutomountedKey) KEY(VolumeIsJournalingKey) \
    KEY(VolumeIsRootFileSystemKey) KEY(VolumeUUIDStringKey) KEY(VolumeCreationDateKey) \
    KEY(VolumeSupportsPersistentIDsKey) KEY(VolumeSupportsSymbolicLinksKey) KEY(VolumeSupportsHardLinksKey) \
    KEY(VolumeSupportsJournalingKey) KEY(VolumeSupportsSparseFilesKey) KEY(VolumeSupportsZeroRunsKey) \
    KEY(VolumeSupportsCaseSensitiveNamesKey) KEY(VolumeSupportsCasePreservedNamesKey) \
    KEY(VolumeSupportsRootDirectoryDatesKey) KEY(VolumeSupportsVolumeSizesKey) KEY(VolumeSupportsRenamingKey) \
    KEY(VolumeSupportsAdvisoryFileLockingKey) KEY(VolumeSupportsExtendedSecurityKey) \
    KEY(VolumeSupportsFileCloningKey) KEY(VolumeSupportsSwapRenamingKey) KEY(VolumeSupportsExclusiveRenamingKey) \
    KEY(VolumeSupportsImmutableFilesKey) KEY(VolumeSupportsAccessPermissionsKey)
// Of these only the names are known.
#define WITHOUT_VALUES(KEY) \
    KEY(LocalizedTypeDescriptionKey) KEY(LabelColorKey) KEY(LocalizedLabelKey) KEY(EffectiveIconKey) \
    KEY(CustomIconKey) KEY(FileSecurityKey) KEY(TagNamesKey) KEY(QuarantinePropertiesKey) \
    KEY(AddedToDirectoryDateKey) KEY(GenerationIdentifierKey) KEY(DocumentIdentifierKey) \
    KEY(ApplicationIsScriptableKey) KEY(FileContentIdentifierKey) KEY(MayShareFileContentKey) KEY(FileProtectionKey) \
    KEY(VolumeIsEjectableKey) KEY(VolumeIsRemovableKey) KEY(VolumeIsInternalKey) KEY(VolumeIsEncryptedKey) \
    KEY(VolumeMaximumFileSizeKey) KEY(VolumeURLForRemountingKey) KEY(VolumeSupportsCompressionKey) \
    KEY(VolumeSupportsFileProtectionKey) KEY(UbiquitousItemHasUnresolvedConflictsKey) \
    KEY(UbiquitousItemIsDownloadedKey) KEY(UbiquitousItemIsDownloadingKey) KEY(UbiquitousItemIsUploadedKey) \
    KEY(UbiquitousItemIsUploadingKey) KEY(UbiquitousItemPercentDownloadedKey) \
    KEY(UbiquitousItemPercentUploadedKey) KEY(UbiquitousItemDownloadingStatusKey) \
    KEY(UbiquitousItemDownloadingErrorKey) KEY(UbiquitousItemUploadingErrorKey) \
    KEY(UbiquitousItemIsExcludedFromSyncKey)
// These are values of properties, and one is of an answer.
#define VALUES(KEY) \
    KEY(KeysOfUnsetValuesKey) KEY(FileResourceTypeNamedPipe) KEY(FileResourceTypeCharacterSpecial) \
    KEY(FileResourceTypeDirectory) KEY(FileResourceTypeBlockSpecial) KEY(FileResourceTypeRegular) \
    KEY(FileResourceTypeSymbolicLink) KEY(FileResourceTypeSocket) KEY(FileResourceTypeUnknown) \
    KEY(FileProtectionNone) KEY(FileProtectionComplete) KEY(FileProtectionCompleteUnlessOpen) \
    KEY(FileProtectionCompleteUntilFirstUserAuthentication) KEY(UbiquitousItemDownloadingStatusNotDownloaded) \
    KEY(UbiquitousItemDownloadingStatusDownloaded) KEY(UbiquitousItemDownloadingStatusCurrent)

#define KEY(name) CF_EXPORT const CFStringRef kCFURL##name; const CFStringRef kCFURL##name = CFSTR("NSURL" #name);
FILES(KEY)
VOLUMES(KEY)
WITHOUT_VALUES(KEY)
VALUES(KEY)
#undef KEY

enum {
    nothing,
#define KEY(name) name,
    FILES(KEY) first_of_volumes,
    VOLUMES(KEY) first_without_value,
    WITHOUT_VALUES(KEY)
#undef KEY
};
static CFIndex number_of(CFStringRef key) {
    static CFMutableDictionaryRef numbers;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        numbers = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, NULL);
#define KEY(name) CFDictionarySetValue(numbers, CFSTR("NSURL" #name), (void *)(intptr_t)name);
        FILES(KEY)
        VOLUMES(KEY)
        WITHOUT_VALUES(KEY)
#undef KEY
    });
    return (CFIndex)CFDictionaryGetValue(numbers, key);
}

#pragma mark Reading

// What is known of a file so far.
struct item {
    CFURLRef url;
    char path[PATH_MAX];
    struct stat its;
    BOOL knows_volume, knows_abilities;
    struct statfs volume;
    vol_capabilities_attr_t abilities;
};

static CFErrorRef error_for(int number, bool reads, CFURLRef url) {
    CFStringRef path = CFURLCopyFileSystemPath(url, kCFURLPOSIXPathStyle);
    const void *keys[] = {CFSTR("NSURL"), CFSTR("NSFilePath")}, *values[] = {url, path};
    CFDictionaryRef info = CFDictionaryCreate(NULL, keys, values, path ? 2 : 1, &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
    CFErrorRef error = _CFFileErrorCreate(number, reads, info);
    CFRelease(info);
    if (path) CFRelease(path);
    return error;
}
static BOOL find(struct item *item, CFURLRef url, CFErrorRef *error) {
    memset(item, 0, sizeof(*item));
    item->url = url;
    int number = 0;
    CFStringRef scheme = CFURLCopyScheme(url);
    BOOL is_file = scheme && CFStringCompare(scheme, CFSTR("file"), kCFCompareCaseInsensitive) == kCFCompareEqualTo;
    if (scheme) CFRelease(scheme);
    if (!is_file || !CFURLGetFileSystemRepresentation(url, true, (UInt8 *)item->path, sizeof(item->path)))
        number = EINVAL;
    else if (lstat(item->path, &item->its))
        number = errno;
    if (!number) return YES;
    if (error)
        *error = is_file ? error_for(number, true, url) : CFErrorCreate(NULL, kCFErrorDomainCocoa, 262, NULL);
    return NO;
}

static CFTypeRef flag(BOOL is) { return CFRetain(is ? kCFBooleanTrue : kCFBooleanFalse); }
static CFTypeRef number(long long value) { return CFNumberCreate(NULL, kCFNumberLongLongType, &value); }
static CFTypeRef date(struct timespec its) {
    return CFDateCreate(NULL, (double)its.tv_sec - kCFAbsoluteTimeIntervalSince1970 + 1e-9 * (double)its.tv_nsec);
}
static CFStringRef text(const char *its) { return CFStringCreateWithFileSystemRepresentation(NULL, its); }

static const char *name_of(struct item *item) {
    const char *last = strrchr(item->path, '/');
    return last && last[1] ? last + 1 : item->path;
}
static BOOL is_extension(struct item *item, const char *wanted) {
    const char *dot = strrchr(name_of(item), '.');
    return dot && dot != name_of(item) && !strcasecmp(dot + 1, wanted);
}
static BOOL is_package(struct item *item) {
    static const char *const kinds[] = {"app",    "bundle",   "framework", "kext",   "plugin", "xpc",
                                        "appex",  "prefPane", "mdimporter", "qlgenerator", "pkg", "rtfd",
                                        "service", "component", "saver", "playground", "xcodeproj", "xcarchive"};
    if (!S_ISDIR(item->its.st_mode)) return NO;
    for (size_t one = 0; one < sizeof(kinds) / sizeof(*kinds); one++)
        // A framework is a folder to those who look at it, though it is a bundle.
        if (is_extension(item, kinds[one])) return strcmp(kinds[one], "framework") != 0;
    return NO;
}
static struct statfs *volume(struct item *item) {
    if (!item->knows_volume && statfs(item->path, &item->volume)) return NULL;
    item->knows_volume = YES;
    return &item->volume;
}
// Asks for one property of a volume. The answer has its length before it.
static BOOL ask_volume(struct item *item, uint32_t what, void *room, size_t size) {
    struct statfs *its = volume(item);
    struct attrlist ask = {.bitmapcount = ATTR_BIT_MAP_COUNT, .volattr = ATTR_VOL_INFO | what};
    struct {
        uint32_t length;
        char value[60];
    } __attribute__((packed, aligned(4))) answer = {0};
    if (!its || size > sizeof(answer.value) || getattrlist(its->f_mntonname, &ask, &answer, sizeof(answer), 0)) return NO;
    if (answer.length < size + 4) return NO;
    memcpy(room, answer.value, size);
    return YES;
}
static CFTypeRef able(struct item *item, int group, uint32_t what) {
    if (!item->knows_abilities) {
        item->knows_abilities = YES;
        ask_volume(item, ATTR_VOL_CAPABILITIES, &item->abilities, sizeof(item->abilities));
    }
    return flag((item->abilities.valid[group] & item->abilities.capabilities[group] & what) != 0);
}
static CFTypeRef type_of(mode_t mode) {
    switch (mode & S_IFMT) {
    case S_IFREG: return CFRetain(kCFURLFileResourceTypeRegular);
    case S_IFDIR: return CFRetain(kCFURLFileResourceTypeDirectory);
    case S_IFLNK: return CFRetain(kCFURLFileResourceTypeSymbolicLink);
    case S_IFIFO: return CFRetain(kCFURLFileResourceTypeNamedPipe);
    case S_IFSOCK: return CFRetain(kCFURLFileResourceTypeSocket);
    case S_IFCHR: return CFRetain(kCFURLFileResourceTypeCharacterSpecial);
    case S_IFBLK: return CFRetain(kCFURLFileResourceTypeBlockSpecial);
    }
    return CFRetain(kCFURLFileResourceTypeUnknown);
}

static const char no_backup[] = "com.apple.metadata:com_apple_backup_excludeItem";

static CFTypeRef file_value(struct item *item, CFIndex key) {
    struct stat *its = &item->its;
    mode_t mode = its->st_mode;
    switch (key) {
    case NameKey: return text(name_of(item));
    case LocalizedNameKey: {
        CFStringRef name = text(name_of(item));
        if (!is_package(item) || !name) return name;
        CFMutableStringRef shown = CFStringCreateMutableCopy(NULL, 0, name);
        CFRelease(name);
        if (is_extension(item, "app")) CFStringDelete(shown, CFRangeMake(CFStringGetLength(shown) - 4, 4));
        return shown;
    }
    case IsRegularFileKey: return flag(S_ISREG(mode));
    case IsDirectoryKey: return flag(S_ISDIR(mode));
    case IsSymbolicLinkKey:
    case IsAliasFileKey: return flag(S_ISLNK(mode));
    case IsVolumeKey: return flag(S_ISDIR(mode) && volume(item) && !strcmp(volume(item)->f_mntonname, item->path));
    case IsPackageKey: return flag(is_package(item));
    case IsApplicationKey: return flag(S_ISDIR(mode) && is_extension(item, "app"));
    case IsSystemImmutableKey: return flag((its->st_flags & SF_IMMUTABLE) != 0);
    case IsUserImmutableKey: return flag((its->st_flags & UF_IMMUTABLE) != 0);
    case IsHiddenKey: return flag((its->st_flags & UF_HIDDEN) || *name_of(item) == '.');
    case HasHiddenExtensionKey: return flag(is_extension(item, "app"));
    case CreationDateKey: return date(its->st_birthtimespec);
    case ContentAccessDateKey: return date(its->st_atimespec);
    case ContentModificationDateKey: return date(its->st_mtimespec);
    case AttributeModificationDateKey: return date(its->st_ctimespec);
    case LinkCountKey: return number(its->st_nlink);
    case ParentDirectoryURLKey:
        return strcmp(item->path, "/") ? CFURLCreateCopyDeletingLastPathComponent(NULL, item->url) : NULL;
    case VolumeURLKey: {
        const char *path = volume(item) ? volume(item)->f_mntonname : NULL;
        return path ? CFURLCreateFromFileSystemRepresentation(NULL, (UInt8 *)path, (CFIndex)strlen(path), true) : NULL;
    }
    case TypeIdentifierKey:
        if (S_ISLNK(mode)) return CFRetain(CFSTR("public.symlink"));
        return S_ISDIR(mode) && !is_package(item) ? CFRetain(CFSTR("public.folder")) : NULL;
    case LabelNumberKey: return number(0);
    case FileResourceIdentifierKey: {
        uint64_t both[] = {its->st_ino, (uint64_t)its->st_dev};
        return CFDataCreate(NULL, (UInt8 *)both, sizeof(both));
    }
    case VolumeIdentifierKey: return CFDataCreate(NULL, (UInt8 *)&its->st_dev, sizeof(its->st_dev));
    case PreferredIOBlockSizeKey: return number(its->st_blksize);
    case IsReadableKey: return flag(!access(item->path, R_OK));
    case IsWritableKey: return flag(!access(item->path, W_OK));
    case IsExecutableKey: return flag(!access(item->path, X_OK));
    case IsExcludedFromBackupKey: return flag(getxattr(item->path, no_backup, NULL, 0, 0, XATTR_NOFOLLOW) > 0);
    case PathKey: return text(item->path);
    case CanonicalPathKey: {
        char path[PATH_MAX];
        return realpath(item->path, path) ? text(path) : NULL;
    }
    case FileResourceTypeKey: return type_of(mode);
    // A folder has no size of its own.
    case FileSizeKey:
    case TotalFileSizeKey: return S_ISDIR(mode) ? NULL : number(its->st_size);
    case FileAllocatedSizeKey:
    case TotalFileAllocatedSizeKey: return S_ISDIR(mode) ? NULL : number(its->st_blocks * 512);
    case IsSparseKey: return flag(S_ISREG(mode) && its->st_blocks * 512 < its->st_size);
    case MayHaveExtendedAttributesKey: return flag(listxattr(item->path, NULL, 0, XATTR_NOFOLLOW) > 0);
    case IsMountTriggerKey:
    case IsPurgeableKey:
    case IsUbiquitousItemKey: return flag(NO);
    }
    return NULL;
}
static CFTypeRef volume_value(struct item *item, CFIndex key) {
    struct statfs *its = volume(item);
    if (!its) return NULL;
    switch (key) {
    case VolumeNameKey:
    case VolumeLocalizedNameKey: {
        const char *last = strrchr(its->f_mntonname, '/');
        return text(last && last[1] ? last + 1 : its->f_mntonname);
    }
    case VolumeLocalizedFormatDescriptionKey: return text(its->f_fstypename);
    case VolumeTotalCapacityKey: return number((long long)its->f_blocks * its->f_bsize);
    case VolumeAvailableCapacityKey:
    case VolumeAvailableCapacityForImportantUsageKey:
    case VolumeAvailableCapacityForOpportunisticUsageKey: return number((long long)its->f_bavail * its->f_bsize);
    case VolumeResourceCountKey: return number((long long)(its->f_files - its->f_ffree));
    case VolumeIsReadOnlyKey: return flag((its->f_flags & MNT_RDONLY) != 0);
    case VolumeIsBrowsableKey: return flag(!(its->f_flags & MNT_DONTBROWSE));
    case VolumeIsLocalKey: return flag((its->f_flags & MNT_LOCAL) != 0);
    case VolumeIsAutomountedKey: return flag((its->f_flags & MNT_AUTOMOUNTED) != 0);
    case VolumeIsJournalingKey: return flag((its->f_flags & MNT_JOURNALED) != 0);
    case VolumeIsRootFileSystemKey: return flag((its->f_flags & MNT_ROOTFS) != 0);
    case VolumeUUIDStringKey: {
        uuid_t uuid;
        uuid_string_t written;
        if (!ask_volume(item, ATTR_VOL_UUID, uuid, sizeof(uuid))) return NULL;
        uuid_unparse_upper(uuid, written);
        return CFStringCreateWithCString(NULL, written, kCFStringEncodingASCII);
    }
    case VolumeCreationDateKey: {
        struct stat root;
        return stat(its->f_mntonname, &root) ? NULL : date(root.st_birthtimespec);
    }
#define ABLE(name, group, what) \
    case VolumeSupports##name##Key: return able(item, VOL_CAPABILITIES_##group, what);
        ABLE(PersistentIDs, FORMAT, VOL_CAP_FMT_PERSISTENTOBJECTIDS)
        ABLE(SymbolicLinks, FORMAT, VOL_CAP_FMT_SYMBOLICLINKS)
        ABLE(HardLinks, FORMAT, VOL_CAP_FMT_HARDLINKS)
        ABLE(Journaling, FORMAT, VOL_CAP_FMT_JOURNAL)
        ABLE(SparseFiles, FORMAT, VOL_CAP_FMT_SPARSE_FILES)
        ABLE(ZeroRuns, FORMAT, VOL_CAP_FMT_ZERO_RUNS)
        ABLE(CaseSensitiveNames, FORMAT, VOL_CAP_FMT_CASE_SENSITIVE)
        ABLE(CasePreservedNames, FORMAT, VOL_CAP_FMT_CASE_PRESERVING)
        ABLE(VolumeSizes, FORMAT, VOL_CAP_FMT_FAST_STATFS)
        ABLE(Renaming, INTERFACES, VOL_CAP_INT_VOL_RENAME)
        ABLE(AdvisoryFileLocking, INTERFACES, VOL_CAP_INT_ADVLOCK)
        ABLE(ExtendedSecurity, INTERFACES, VOL_CAP_INT_EXTENDED_SECURITY)
        ABLE(FileCloning, INTERFACES, VOL_CAP_INT_CLONE)
        ABLE(SwapRenaming, INTERFACES, VOL_CAP_INT_RENAME_SWAP)
        ABLE(ExclusiveRenaming, INTERFACES, VOL_CAP_INT_RENAME_EXCL)
#undef ABLE
    case VolumeSupportsRootDirectoryDatesKey: {
        CFTypeRef without = able(item, VOL_CAPABILITIES_FORMAT, VOL_CAP_FMT_NO_ROOT_TIMES);
        CFRelease(without);
        return flag(without != kCFBooleanTrue);
    }
    case VolumeSupportsImmutableFilesKey: {
        CFTypeRef without = able(item, VOL_CAPABILITIES_FORMAT, VOL_CAP_FMT_NO_IMMUTABLE_FILES);
        CFRelease(without);
        return flag(without != kCFBooleanTrue);
    }
    case VolumeSupportsAccessPermissionsKey: return flag(!(its->f_flags & MNT_UNKNOWNPERMISSIONS));
    }
    return NULL;
}
static CFTypeRef value_for(struct item *item, CFStringRef name) {
    CFIndex key = number_of(name);
    return key > first_of_volumes ? volume_value(item, key) : file_value(item, key);
}

#pragma mark Values that a program sets for a URL alone

static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
static CFTypeRef own_value(CFURLRef url, CFStringRef key) {
    if (!__CFURLResourceInfoPtr(url)) return NULL;
    os_unfair_lock_lock(&lock);
    CFTypeRef value = CFDictionaryGetValue(__CFURLResourceInfoPtr(url), key);
    if (value) CFRetain(value);
    os_unfair_lock_unlock(&lock);
    return value;
}
static void set_own(CFURLRef url, CFStringRef key, CFTypeRef value) {
    os_unfair_lock_lock(&lock);
    CFMutableDictionaryRef own = __CFURLResourceInfoPtr(url);
    CFTypeRef before = NULL;
    if (!own && value) {
        own = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        __CFURLSetResourceInfoPtr(url, own);
    }
    if (own && (before = CFDictionaryGetValue(own, key))) CFRetain(before);
    if (own && value)
        CFDictionarySetValue(own, key, value);
    else if (own)
        CFDictionaryRemoveValue(own, key);
    os_unfair_lock_unlock(&lock);
    if (before) CFRelease(before);
}

#pragma mark Writing

static int set_times(struct item *item, CFIndex key, CFDateRef when) {
    double seconds = CFDateGetAbsoluteTime(when) + kCFAbsoluteTimeIntervalSince1970, whole = floor(seconds);
    struct timespec its = {(time_t)whole, (long)((seconds - whole) * 1e9)};
    struct attrlist ask = {.bitmapcount = ATTR_BIT_MAP_COUNT};
    ask.commonattr = key == CreationDateKey ? ATTR_CMN_CRTIME
                     : key == ContentModificationDateKey ? ATTR_CMN_MODTIME : ATTR_CMN_ACCTIME;
    return setattrlist(item->path, &ask, &its, sizeof(its), FSOPT_NOFOLLOW) ? errno : 0;
}
static int set_flag(struct item *item, uint32_t what, CFBooleanRef is) {
    uint32_t flags = is == kCFBooleanTrue ? item->its.st_flags | what : item->its.st_flags & ~what;
    return lchflags(item->path, flags) ? errno : 0;
}
static int set_value(struct item *item, CFStringRef name, CFTypeRef value) {
    CFIndex key = number_of(name);
    CFTypeID type = value ? CFGetTypeID(value) : 0;
    switch (key) {
    case CreationDateKey:
    case ContentModificationDateKey:
    case ContentAccessDateKey: return type == CFDateGetTypeID() ? set_times(item, key, value) : EINVAL;
    case IsHiddenKey: return type == CFBooleanGetTypeID() ? set_flag(item, UF_HIDDEN, value) : EINVAL;
    case IsUserImmutableKey: return type == CFBooleanGetTypeID() ? set_flag(item, UF_IMMUTABLE, value) : EINVAL;
    case IsExcludedFromBackupKey: {
        // It holds the name of the service that leaves the file out, as a property list.
        static const char list[] = "bplist00_\x10\x11" "com.apple.backupd\x08\0\0\0\0\0\0\x01\x01\0\0\0\0\0\0\0\x01"
                                   "\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x1c";
        if (type != CFBooleanGetTypeID()) return EINVAL;
        if (value == kCFBooleanTrue)
            return setxattr(item->path, no_backup, list, sizeof(list) - 1, 0, XATTR_NOFOLLOW) ? errno : 0;
        return removexattr(item->path, no_backup, XATTR_NOFOLLOW) && errno != ENOATTR ? errno : 0;
    }
    case NameKey: {
        char to[PATH_MAX], its[NAME_MAX + 1];
        if (type != CFStringGetTypeID() || !CFStringGetFileSystemRepresentation(value, its, sizeof(its)) || !*its ||
            strchr(its, '/'))
            return EINVAL;
        size_t before = (size_t)(name_of(item) - item->path);
        if (before + strlen(its) >= sizeof(to)) return ENAMETOOLONG;
        memcpy(to, item->path, before);
        strcpy(to + before, its);
        struct stat there;
        if (!lstat(to, &there) && (there.st_ino != item->its.st_ino || there.st_dev != item->its.st_dev)) return EEXIST;
        return rename(item->path, to) ? errno : 0;
    }
    }
    // The others can only be read, and to set one does nothing.
    return 0;
}

#pragma mark CoreFoundation's functions

Boolean CFURLCopyResourcePropertyForKey(CFURLRef url, CFStringRef key, void *value, CFErrorRef *error) {
    if (value) *(CFTypeRef *)value = NULL;
    CFTypeRef own = own_value(url, key);
    if (!own) {
        struct item item;
        if (!find(&item, url, error)) return false;
        own = value_for(&item, key);
    }
    if (value)
        *(CFTypeRef *)value = own;
    else if (own)
        CFRelease(own);
    return true;
}
CFDictionaryRef CFURLCopyResourcePropertiesForKeys(CFURLRef url, CFArrayRef keys, CFErrorRef *error) {
    struct item item;
    if (!find(&item, url, error)) return NULL;
    CFMutableDictionaryRef values =
        CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    for (CFIndex one = 0, count = CFArrayGetCount(keys); one < count; one++) {
        CFStringRef key = CFArrayGetValueAtIndex(keys, one);
        CFTypeRef value = own_value(url, key);
        if (!value) value = value_for(&item, key);
        if (!value) continue;
        CFDictionarySetValue(values, key, value);
        CFRelease(value);
    }
    return values;
}
Boolean CFURLSetResourcePropertyForKey(CFURLRef url, CFStringRef key, CFTypeRef value, CFErrorRef *error) {
    struct item item;
    if (!find(&item, url, error)) return false;
    int failed = set_value(&item, key, value);
    if (failed && error) *error = error_for(failed, false, url);
    return !failed;
}
Boolean CFURLSetResourcePropertiesForKeys(CFURLRef url, CFDictionaryRef values, CFErrorRef *error) {
    CFIndex count = CFDictionaryGetCount(values);
    const void **keys = malloc(2 * (size_t)(count + 1) * sizeof(*keys)), **its = keys + count;
    CFDictionaryGetKeysAndValues(values, keys, its);
    CFIndex done = 0;
    // The name comes last: the URL is of the name before it.
    for (int names = 0; names < 2; names++)
        for (CFIndex one = 0; one < count && done >= 0; one++) {
            if (CFEqual(keys[one], kCFURLNameKey) != names) continue;
            done = CFURLSetResourcePropertyForKey(url, keys[one], its[one], error) ? done + 1 : -1;
        }
    free(keys);
    return done >= 0;
}
void CFURLSetTemporaryResourcePropertyForKey(CFURLRef url, CFStringRef key, CFTypeRef value) {
    set_own(url, key, value);
}
void CFURLClearResourcePropertyCacheForKey(CFURLRef url, CFStringRef key) { set_own(url, key, NULL); }
void CFURLClearResourcePropertyCache(CFURLRef url) {
    if (!__CFURLResourceInfoPtr(url)) return;
    os_unfair_lock_lock(&lock);
    CFDictionaryRef before = CFDictionaryCreateCopy(NULL, __CFURLResourceInfoPtr(url));
    CFDictionaryRemoveAllValues(__CFURLResourceInfoPtr(url));
    os_unfair_lock_unlock(&lock);
    CFRelease(before);
}
Boolean CFURLResourceIsReachable(CFURLRef url, CFErrorRef *error) {
    struct item item;
    return find(&item, url, error);
}
// There is no sandbox, so every file is as near as another.
Boolean CFURLStartAccessingSecurityScopedResource(CFURLRef url) { return true; }
void CFURLStopAccessingSecurityScopedResource(CFURLRef url) {}
