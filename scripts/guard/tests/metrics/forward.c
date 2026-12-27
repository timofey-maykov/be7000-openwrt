// Guest-only IPv4 forwarding workload. Both ends terminate in this process.
#include <arpa/inet.h>
#include <fcntl.h>
#include <linux/if.h>
#include <linux/if_tun.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

static int endpoint(const char *name)
{
    struct ifreq req = {.ifr_flags = IFF_TUN | IFF_NO_PI};
    strcpy(req.ifr_name, name);
    int fd = open("/dev/net/tun", O_RDWR | O_CLOEXEC);
    if (fd < 0 || ioctl(fd, TUNSETIFF, &req)) {
        perror(name);
        exit(1);
    }
    return fd;
}

static double now(void)
{
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts)) exit(1);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

static uint16_t checksum(const unsigned char *p)
{
    unsigned sum = 0;
    for (int i=0; i<20; i+=2) sum += p[i]*256u+p[i+1];
    while (sum>>16) sum = (sum & 65535)+(sum>>16);
    return htons((uint16_t)~sum);
}

int main(int argc, char **argv)
{
    if (getpid() == 1 || argc != 2 || access("/tmp/beam-virtual-test", F_OK)) return 2;
    unsigned seconds = (unsigned)atoi(argv[1]);
    if (!seconds || seconds > 60) return 2;
    alarm(seconds + 8);
    int in=endpoint("labin"), out=endpoint("labout");
    if (system("ip addr add 192.0.2.1/24 dev labin && ip link set labin up && "
               "ip addr add 198.51.100.1/24 dev labout && ip link set labout up && "
               "echo 1 >/proc/sys/net/ipv4/ip_forward")) return 1;
    // 1400 bytes, DF, UDP without optional checksum, source and sink in TEST-NET.
    unsigned char p[1400]={0x45,0,5,120,0,0,64,0,64,17,0,0,192,0,2,2,198,51,100,2,8,1,8,2,5,100};
    uint16_t sum=checksum(p);
    memcpy(p+10,&sum,sizeof sum);
    unsigned char q[sizeof p+1];
    double start=now(), elapsed;
    uint32_t count=0;
    do {
        for (int i=0;i<128;i++) {
            memcpy(p+28,&count,sizeof count);
            if (write(in,p,sizeof p)!=sizeof p) { perror("inject"); return 1; }
            ssize_t size;
            // Ignore IPv6 link-local control packets on the same interface.
            do { size=read(out,q,sizeof q); } while (size>0 && (q[0]>>4)==6);
            if (size<0) { perror("receive"); return 1; }
            if (size!=sizeof p || q[8]!=63 || checksum(q)!=0 || memcmp(p,q,8) || q[9]!=17 ||
                memcmp(p+12,q+12,sizeof p-12)) {
                fprintf(stderr,"Unexpected frame size=%zd, first byte=%x, ttl=%u, count=%u\n",size,q[0],q[8],count);
                return 1;
            }
            count++;
        }
        if (count==128) { puts("FORWARD-READY"); fflush(stdout); }
        elapsed=now()-start;
    } while (elapsed<seconds && access("/tmp/beam-stop-load", F_OK));
    printf("METRIC packets %u\nMETRIC seconds %.6f\nMETRIC mbit_s %.3f\n",
           count,elapsed,count*1400.0*8/elapsed/1e6);
    return 0;
}
