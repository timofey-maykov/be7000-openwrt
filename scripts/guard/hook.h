// Disposable runtime for offline shell hooks, invoked only in preinit.
// No live root, device nodes, sockets, inherited descriptors or capabilities.
#include <grp.h>
#include <sched.h>
#include <signal.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <stddef.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>

#define OK_CALL(n) BPF_JUMP(BPF_JMP|BPF_JEQ|BPF_K,SYS_##n,0,1), BPF_STMT(BPF_RET|BPF_K,SECCOMP_RET_ALLOW)
static int guard_filter(void) {
#ifndef __aarch64__
    return -1;
#else
    static struct sock_filter ops[]={
        BPF_STMT(BPF_LD|BPF_W|BPF_ABS,offsetof(struct seccomp_data,arch)),
        BPF_JUMP(BPF_JMP|BPF_JEQ|BPF_K,AUDIT_ARCH_AARCH64,1,0),
        BPF_STMT(BPF_RET|BPF_K,SECCOMP_RET_KILL_PROCESS),
        BPF_STMT(BPF_LD|BPF_W|BPF_ABS,offsetof(struct seccomp_data,nr)),
        OK_CALL(read), OK_CALL(write), OK_CALL(readv), OK_CALL(writev),
        OK_CALL(close), OK_CALL(openat), OK_CALL(fstat), OK_CALL(newfstatat),
        OK_CALL(lseek), OK_CALL(fcntl), OK_CALL(dup), OK_CALL(dup3), OK_CALL(pipe2),
        OK_CALL(readlinkat), OK_CALL(faccessat), OK_CALL(getdents64), OK_CALL(chdir),
        OK_CALL(getcwd), OK_CALL(umask), OK_CALL(mkdirat), OK_CALL(unlinkat),
        OK_CALL(renameat), OK_CALL(ftruncate), OK_CALL(fsync), OK_CALL(flock),
        OK_CALL(fchmod), OK_CALL(fchmodat), OK_CALL(utimensat),
        OK_CALL(brk), OK_CALL(mmap), OK_CALL(mprotect), OK_CALL(munmap),
        OK_CALL(mremap), OK_CALL(madvise), OK_CALL(set_tid_address),
        OK_CALL(rt_sigaction), OK_CALL(rt_sigprocmask), OK_CALL(rt_sigreturn),
        OK_CALL(rt_sigtimedwait), OK_CALL(sigaltstack), OK_CALL(futex),
        OK_CALL(getpid), OK_CALL(gettid), OK_CALL(getppid), OK_CALL(getuid), OK_CALL(getgroups),
        OK_CALL(geteuid), OK_CALL(getgid), OK_CALL(getegid), OK_CALL(getpgid),
        OK_CALL(clock_gettime), OK_CALL(nanosleep), OK_CALL(clock_nanosleep),
        OK_CALL(gettimeofday), OK_CALL(getrandom), OK_CALL(uname), OK_CALL(ppoll),
        OK_CALL(wait4), OK_CALL(execve), OK_CALL(exit), OK_CALL(exit_group),
        // clone only for ordinary children, without namespace flags.
        BPF_JUMP(BPF_JMP|BPF_JEQ|BPF_K,SYS_clone,0,3),
        BPF_STMT(BPF_LD|BPF_W|BPF_ABS,offsetof(struct seccomp_data,args[0])),
        BPF_JUMP(BPF_JMP|BPF_JSET|BPF_K,~(CLONE_VM|CLONE_VFORK|CSIGNAL),1,0),
        BPF_STMT(BPF_RET|BPF_K,SECCOMP_RET_ALLOW),
        BPF_STMT(BPF_RET|BPF_K,SECCOMP_RET_ERRNO|EPERM)
    };
    struct sock_fprog prog={sizeof ops/sizeof *ops,ops};
    return prctl(PR_SET_SECCOMP,SECCOMP_MODE_FILTER,&prog);
#endif
}
#undef OK_CALL
static int cap_resource(int which,rlim_t bound) {
    struct rlimit lim={bound,bound};
    return setrlimit(which,&lim);
}
static int run_hook(char **argv) {
    // Run as PID 1 of a private PID namespace. On exit the kernel also
    // tears down children which survived the shell. Parent enforces wall time.
    if(getuid()!=0 || unshare(CLONE_NEWPID|CLONE_NEWNET|CLONE_NEWIPC))return 125;
    pid_t pid=fork();
    if(pid<0)return 125;
    if(pid==0){
        if(prctl(PR_SET_NO_NEW_PRIVS,1,0,0,0))_exit(125);
        int null=open("/dev/null",O_RDWR);
        if(null<0 || dup2(null,0)<0 || dup2(null,1)<0 || dup2(null,2)<0)_exit(125);
        if(syscall(SYS_close_range,3u,~0u,0))_exit(125);
        if(chroot(argv[2]) || chdir("/") || setgroups(0,NULL) ||
           setgid(65534) || setuid(65534) || prctl(PR_SET_PDEATHSIG,SIGKILL))_exit(125);
        if(cap_resource(RLIMIT_CORE,0) || cap_resource(RLIMIT_CPU,2) ||
           cap_resource(RLIMIT_AS,16*1024*1024) || cap_resource(RLIMIT_NPROC,12) ||
           cap_resource(RLIMIT_FSIZE,65536) || cap_resource(RLIMIT_NOFILE,32))_exit(125);
        umask(077);
        char *env[]={"PATH=/bin:/sbin","HOME=/tmp","IPKG_INSTROOT=/","LC_ALL=C",NULL};
        char *args[]={"sh","/hook",argv[3],argv[4],NULL};
        if(guard_filter())_exit(125);
        execve("/bin/sh",args,env);
        _exit(125);
    }
    int status;
    for(int tick=0;tick<200;tick++){
        pid_t done=waitpid(pid,&status,WNOHANG);
        if(done==pid)return WIFEXITED(status)?WEXITSTATUS(status):125;
        if(done<0 && errno!=EINTR)break;
        usleep(20000);
    }
    kill(pid,SIGKILL);
    while(waitpid(pid,&status,0)<0 && errno==EINTR){}
    return 124;
}
