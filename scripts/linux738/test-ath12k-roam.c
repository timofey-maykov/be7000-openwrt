#include <stdbool.h>
#include <stdint.h>
#include <assert.h>
#include <string.h>
#include <stdio.h>
typedef uint64_t u64;
typedef uint32_t u32;
#define HZ 100
#define ATH12K_FLUSH_TIMEOUT 500UL
#define ATH12K_HW_MAX_QUEUES 4
#define DP_TX_COMP_RING_SIZE(x) 512
#define BIT(x) (1U << (x))
#define GENMASK(h,l) 255
#define NL80211_IFTYPE_AP 3
#define NL80211_IFTYPE_MESH_POINT 7
#define max(a,b) ((a)>(b)?(a):(b))
#define jiffies_to_msecs(n) ((unsigned)(n)*10)
#define msecs_to_jiffies(n) ((n)/10UL)
#define time_after_eq(a,b) ((long)((a)-(b))>=0)
#define min(a,b) ((a)<(b)?(a):(b))
#define atomic_read(x) (*(x))
#define READ_ONCE(x) (x)
#define smp_load_acquire(x) (*(x))
#define spin_lock_bh(x) assert(!held++)
#define spin_unlock_bh(x) assert(held--==1)
#define list_for_each_entry(d,list,field) for(d=*(list);d;d=d->next)
#define lockdep_assert_wiphy(x)
#define wiphy_dereference(w,x) (x)
#define wiphy_work_flush(w,x)
#define EXPORT_SYMBOL(x)
#define net_ratelimit() 1
#define ath12k_info(a,...) printf(__VA_ARGS__)
#define ath12k_warn(a,...) printf(__VA_ARGS__)
#define ath12k_ab_to_dp(x) mock_dp
#define ath12k_ar_to_hw(x) (&hw)
#define ath12k_sta_to_ahsta(x) (x)
#define ath12k_hw_to_ah(x) mock_ah
#define ath12k_vif_to_ahvif(x) (&av)
#define for_each_ar(ah,a,i) for(i=0,a=(ah)->one;i<1;i++)
#define ath12k_mac_op_flush(a,b,c,d) (fallback++)
#define usleep_range(a,b) (jiffies++)
#define wait_event_timeout(w,cond,t) ({ unsigned long n=(t); while(!(cond)&&n){step();n--;} (cond)?1:0; })
struct ieee80211_hw {int x;} hw;
struct ieee80211_vif {int type,valid_links;} vif;
struct ieee80211_sta {u64 tx_cookie; int valid_links; char addr[6];} sta;
struct ath12k_tx_desc_info {bool submitted,roam_group;int mac_id;unsigned char roam_tid;u32 roam_start;struct {u64 sta_cookie;void *hw;struct ieee80211_vif *vif;}peer;struct ath12k_tx_desc_info *next;} ds[64];
struct dp_tx_ring {int tx_status_head,tx_status_tail;};
struct params {int max_tx_ring;} prm={1};
struct ath12k_dp {struct ath12k_tx_desc_info *tx_desc_used_list[4];struct params *hw_params;struct dp_tx_ring tx_ring[4];int tx_diag_wbm[4],tx_diag_calls[4],tx_diag_invalid_stats,tx_diag_released;} dp;
struct ath12k {int num_pending_mgmt_tx;unsigned pdev_idx;struct {int num_tx_pending;}dp;} radio;
struct ath12k_hw {struct ath12k *one;} ah={&radio};
struct ath12k_link_vif {bool is_started;struct ath12k *ar;unsigned vdev_id;} lv={true,&radio,7};
struct ath12k_vif {unsigned links_map;struct ath12k_link_vif *link[1];} av={1,{&lv}};
unsigned long jiffies;
int held, fallback, cmd, err, finish, mgmt, partial;
static int ath12k_wmi_send_peer_flush_tids_cmd(struct ath12k *a,char *addr,unsigned mask,unsigned id){
 assert(!held&&a==&radio&&addr==sta.addr&&mask==255&&id==7); cmd++;return err;
}
static void step(void){
 assert(!held);jiffies++;
 if(finish && !--finish){dp.tx_diag_released+=radio.dp.num_tx_pending;memset(dp.tx_desc_used_list,0,sizeof dp.tx_desc_used_list);radio.dp.num_tx_pending=0;}
 if(partial && !--partial){
  assert(ds[4].next==&ds[0]);ds[4].next=ds[0].next;dp.tx_diag_released++;radio.dp.num_tx_pending--;
 }
 if(mgmt && !--mgmt)radio.num_pending_mgmt_tx=0;
}
static struct ath12k_dp *mock_dp=&dp;static struct ath12k_hw *mock_ah=&ah;
#include "sta.c"
static void setup(int own){
 memset(&dp,0,sizeof dp);dp.hw_params=&prm;dp.tx_ring[0].tx_status_tail=511;
 memset(ds,0,sizeof ds);sta.tx_cookie=2;vif.type=3;sta.valid_links=vif.valid_links=0;
 jiffies=0;cmd=err=finish=mgmt=fallback=partial=0;radio.num_pending_mgmt_tx=0;radio.dp.num_tx_pending=64;
 for(int i=0;i<64;i++){
  ds[i].peer.vif=&vif;ds[i].submitted=true;ds[i].peer.hw=&hw;ds[i].peer.sta_cookie=i<own?2:3;
  ds[i].next=dp.tx_desc_used_list[i%4];dp.tx_desc_used_list[i%4]=&ds[i];
 }
}
static void snapshot(struct ath12k_sta_queue *q){
#ifdef TEST_MESH
 ath12k_sta_queue_snapshot(&radio,&vif,2,q);
#else
 ath12k_sta_queue_snapshot(&radio,2,q);
#endif
}
static void run(int c,int f,unsigned long elapsed){
 unsigned long start=jiffies;ath12k_mac_op_flush_sta(&hw,&vif,&sta);
 assert(!held&&cmd==c&&fallback==f&&jiffies-start==elapsed);
}
int main(void){
 setup(0);run(0,0,0);
 setup(64);run(1,0,500);
 setup(64);finish=2;run(1,0,2);
 setup(64);err=-1;run(1,0,500);
 setup(0);ds[0].peer.sta_cookie=0;run(0,0,500);
 setup(0);ds[1].submitted=false;run(0,0,500);
 setup(0);radio.dp.num_tx_pending=65;run(0,0,500);
 setup(0);sta.valid_links=3;run(0,1,0);
 setup(0);vif.valid_links=1;run(0,1,0);
 setup(0);sta.tx_cookie=0;run(0,1,0);
 setup(0);vif.type=1;run(0,1,0);
 setup(0);mgmt=3;radio.num_pending_mgmt_tx=1;run(0,0,3);
 setup(0);ds[3].peer.hw=NULL;run(0,0,500);
 setup(0);ds[1].roam_group=true;ds[3].peer.sta_cookie=2;ds[3].roam_tid=6;
 struct ath12k_sta_queue q;snapshot(&q);
 assert(q.own==1&&q.other==63&&q.group==1&&q.tids==64&&q.fifo==0);
 setup(64);jiffies=~0UL-10;run(1,0,500);
 setup(1);partial=1;run(1,0,2);assert(radio.dp.num_tx_pending==63);
 setup(0);dp.tx_ring[0].tx_status_head=64;snapshot(&q);assert(q.fifo==64);
 setup(0);dp.tx_ring[0].tx_status_head=1;dp.tx_ring[0].tx_status_tail=510;
 snapshot(&q);assert(q.fifo==2);
 setup(0);av.links_map=3;run(0,1,0);av.links_map=1;
 setup(0);lv.is_started=false;run(0,1,0);lv.is_started=true;
 setup(0);memset(dp.tx_desc_used_list,0,sizeof dp.tx_desc_used_list);run(0,0,500);
 setup(0);memset(dp.tx_desc_used_list,0,sizeof dp.tx_desc_used_list);radio.dp.num_tx_pending=0;run(0,0,0);
#ifdef TEST_MESH
 struct ieee80211_vif other={.type=NL80211_IFTYPE_MESH_POINT};
 /* AP traffic must not hold an unrelated mesh teardown until timeout. */
 setup(0);vif.type=NL80211_IFTYPE_MESH_POINT;run(0,0,0);
 setup(1);vif.type=NL80211_IFTYPE_MESH_POINT;partial=1;run(0,0,2);
 assert(radio.dp.num_tx_pending==63);
 setup(1);vif.type=NL80211_IFTYPE_MESH_POINT;run(0,0,500);
 setup(0);vif.type=NL80211_IFTYPE_MESH_POINT;mgmt=4;radio.num_pending_mgmt_tx=1;run(0,0,4);
 setup(0);vif.type=NL80211_IFTYPE_MESH_POINT;sta.valid_links=3;run(0,1,0);
 setup(0);vif.type=NL80211_IFTYPE_MESH_POINT;sta.tx_cookie=0;run(0,1,0);
 /* Only a positively identified foreign group frame may lack a cookie. */
 setup(0);ds[0].peer.sta_cookie=0;ds[0].peer.vif=&other;ds[0].roam_group=true;run(0,0,0);
 setup(0);ds[0].peer.sta_cookie=0;ds[0].peer.vif=&other;run(0,0,500);
 setup(0);ds[0].peer.sta_cookie=0;ds[0].roam_group=true;run(0,0,500);
 setup(0);ds[0].peer.sta_cookie=0;ds[0].peer.vif=NULL;ds[0].roam_group=true;run(0,0,500);
 setup(0);ds[0].peer.sta_cookie=0;ds[0].peer.hw=NULL;ds[0].peer.vif=&other;ds[0].roam_group=true;run(0,0,500);
 setup(1);ds[0].peer.vif=&other;ds[0].roam_group=true;run(1,0,500);
 setup(0);vif.type=NL80211_IFTYPE_MESH_POINT;ds[0].peer.sta_cookie=0;finish=3;run(0,0,3);
 puts("PASS mesh");
#endif
 puts("PASS");
}
