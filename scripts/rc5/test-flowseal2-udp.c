/* Only TEST-NET destinations. The lab has no NIC; both routes are local. */
#include <arpa/inet.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(int argc, char **argv) {
 if (argc==2 && !strcmp(argv[1],"wait")) {usleep(150000);return 0;}
 if (argc!=4) return 1;
 char data[1600]="beam local udp flow", ip[80];
 int len=19, ipv6=argv[1][0]=='v', idx=atoi(argv[1]+ipv6), port=atoi(argv[2]);
 if (idx<1||idx>40||(port!=443 && port!=23456 && port!=50007 && port!=500 && port!=4500)) return 2;
 if (strcmp(argv[3],"-")) {
   FILE *file=fopen(argv[3],"rb"); if (!file) return 3;
   len=fread(data,1,sizeof data,file); fclose(file);
   if (len<=0) return 4;
 }
 int af=ipv6?AF_INET6:AF_INET;
 int fd=socket(af,SOCK_DGRAM,0);
 struct sockaddr_storage ss={0};
 struct sockaddr_in *v=(void *)&ss;
 struct sockaddr_in6 *w=(void *)&ss;
 ss.ss_family=af;
 if (ipv6) w->sin6_port=htons(port);else v->sin_port=htons(port);
 snprintf(ip,sizeof ip,ipv6?"2001:db8:42::%d":"198.51.100.%d",idx);
 if (inet_pton(af,ip,ipv6?(void *)&w->sin6_addr:(void *)&v->sin_addr)!=1) return 5;
 if (fd<0 || sendto(fd,data,len,0,(struct sockaddr *)&ss,ipv6?sizeof *w:sizeof *v)!=len) {perror("local UDP");return 6;}
 close(fd);
 return 0;
}
