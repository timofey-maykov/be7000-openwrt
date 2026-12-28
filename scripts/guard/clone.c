// Copy a quiescent OpenWrt upperdir. Preserve whiteouts, hardlinks, xattrs
// (especially trusted.overlay.opaque), capabilities, ownership and timestamps.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <ftw.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/xattr.h>
#include <unistd.h>
static char *target;
static size_t skip;
static int stage, detach;
struct link { ino_t ino; char *path; struct link *next; };
static struct link *links;
static int attrs(const char *p, const char *out) {
    char keys[65536], value[65536];
    ssize_t n = llistxattr(p,keys,sizeof keys);
    if (n < 0) return errno == ENOTSUP ? 0 : -1;
    for (char *k=keys;k<keys+n;k+=strlen(k)+1) {
        ssize_t len=lgetxattr(p,k,value,sizeof value);
        if (len<0 || lsetxattr(out,k,value,len,0)) return -1;
    }
    return 0;
}
static int file(const char *p, const char *out, const struct stat *st) {
    if (st->st_nlink>1) {
        for (struct link *l=links;l;l=l->next)
            if (l->ino==st->st_ino) return link(l->path,out);
        struct link *l=malloc(sizeof *l);
        if (!l || !(l->path=strdup(out))) return -1;
        l->ino=st->st_ino; l->next=links; links=l;
    }
    int in=open(p,O_RDONLY|O_NOFOLLOW), fd=open(out,O_WRONLY|O_EXCL|O_CREAT,0600);
    if (in<0 || fd<0) return -1;
    char buf[65536]; ssize_t count;
    while ((count=read(in,buf,sizeof buf))>0)
        if (write(fd,buf,count)!=count) return -1;
    return count<0 || close(in) || close(fd) ? -1 : 0;
}
static int copy(const char *p,const struct stat *s,int type,struct FTW *unused) {
    (void)unused;
    char out[PATH_MAX],buf[PATH_MAX];
    if (snprintf(out,sizeof out,"%s%s",target,p+skip)>=(int)sizeof out) return -1;
    // A compact migration only removes or atomically replaces staged
    // entries. Never chmod, chown or write through a link to the live tree.
    if (detach) {
        if (type==FTW_NS || type==FTW_DNR) return -1;
        if (type!=FTW_F || !S_ISREG(s->st_mode) || s->st_nlink<2) return 0;
        struct stat active;
        if (lstat(out,&active)) return errno==ENOENT || errno==ENOTDIR ? 0 : -1;
        return active.st_dev==s->st_dev && active.st_ino==s->st_ino ? unlink(p) : 0;
    }
    if (type==FTW_D) {
        if (mkdir(out,0700)) return -1;
    } else if (type==FTW_SL) {
        ssize_t n=readlink(p,buf,sizeof buf);
        if (n<0 || n>=(ssize_t)sizeof buf) return -1;
        buf[n]=0;
        if (symlink(buf,out)) return -1;
    } else if (type!=FTW_F) return -1;
    else if (S_ISREG(s->st_mode)) {
        // Existing hardlink groups get independent copies, as in a full snapshot.
        if (stage && s->st_nlink==1) return link(p,out);
        if (file(p,out,s)) return -1;
    } else if (S_ISSOCK(s->st_mode) || mknod(out,s->st_mode,s->st_rdev)) return -1;
    if (lchown(out,s->st_uid,s->st_gid) || (type!=FTW_SL && chmod(out,s->st_mode&07777)) ||
        attrs(p,out)) return -1;
    struct timespec ts[]={s->st_atim,s->st_mtim};
    return utimensat(AT_FDCWD,out,ts,AT_SYMLINK_NOFOLLOW);
}
#include "hook.h"
int main(int argc,char **argv) {
    if ((argc==4 || argc==5) && !strcmp(argv[1],"--hook")) return run_hook(argv);
    if (argc==4) {
        stage=!strcmp(argv[1],"--stage");
        detach=!strcmp(argv[1],"--detach");
        if (!stage && !detach) return 2;
        argc--; argv++;
    }
    struct stat s;
    if (argc!=3 || lstat(argv[1],&s) || !S_ISDIR(s.st_mode)) return 2;
    if (detach) {
        struct stat d;
        if (lstat(argv[2],&d) || !S_ISDIR(d.st_mode) || d.st_dev!=s.st_dev || d.st_ino==s.st_ino) return 2;
    }
    skip=strlen(argv[1]); target=argv[2]; umask(077);
    if(nftw(argv[1],copy,16,FTW_PHYS|FTW_MOUNT)) {perror("guard clone");return 1;}
    return 0;
}
