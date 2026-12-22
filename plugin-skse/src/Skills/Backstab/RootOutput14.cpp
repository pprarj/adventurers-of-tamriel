#include "PCH.h"
#include "FullPose14.h"
#include "FullPoseOutput.h"
#include "ActiveRoot.h"
#include <memory>
#include <cstring>
#include <utility>
namespace FullPose14 {
namespace {
using Fn=void (*)(RE::hkbGenerator*,const RE::hkbContext&,const RE::hkbGeneratorOutput**,RE::hkbGeneratorOutput&,float);
struct Hook {std::uintptr_t table{};Fn previous{};};
struct Clock {float time{},weight{};};
struct AppliedPose {Clock clock;std::array<Pose14::Transform,Pose14::bones> pose;};
// Published once per concrete generator class; never move or erase an entry.
std::array<Hook,16> hooks;
std::atomic_size_t hookCount{};
struct Session {
 RE::hkbBehaviorGraph* behavior{};RE::hkbCharacter* character{};
 RE::hkbGenerator* root{};
 std::array<int,Pose14::bones> mapping{};bool female{},firstPerson{};
 RE::NiAVObject* viewRoot{};
 std::atomic<Clock> clock{Clock{}};
 std::atomic<std::shared_ptr<const AppliedPose>> applied;
 std::atomic_uint calls{},ownerCalls{},rootCalls{},writes{},failures{};
 std::atomic_int result{},outputBytes{},trackCount{},poseCount{},poseFlags{};
};
std::atomic<std::shared_ptr<Session>> current;
RE::BSTSmartPointer<RE::BShkbAnimationGraph> graphLease;
std::uint8_t originalFootIK{};bool footOwned{},installed{};
bool Descendant(RE::NiAVObject* node,RE::NiAVObject* root){
 for(unsigned depth=0;node&&depth<64;++depth,node=node->parent)if(node==root)return true;
 return false;
}
void Apply(RE::hkbGenerator* generator,const RE::hkbContext& context,RE::hkbGeneratorOutput& output){
 const auto session=current.load(std::memory_order_acquire);
 if(!session)return;
 session->calls.fetch_add(1,std::memory_order_relaxed);
 // A context can carry an execution wrapper for the same per-actor behavior.
 if(!context.character||(context.character!=session->character&&context.character->behaviorGraph.get()!=session->behavior))return;
 session->ownerCalls.fetch_add(1,std::memory_order_relaxed);
 if(generator!=session->root)return;
 session->rootCalls.fetch_add(1,std::memory_order_relaxed);
 // Write only the selected player's root result, after child blending and chaining.
 // No actor or NiNode mutation is performed on this Havok thread.
 std::byte* block{};std::memcpy(&block,&output,sizeof(block));
 if(!block){session->result.store(static_cast<int>(WriteResult::nullData));session->failures.fetch_add(1);return;}
 const auto* master=reinterpret_cast<const Master*>(block);
 session->outputBytes.store(master->bytes);session->trackCount.store(master->count);
 if(master->bytes<16||master->bytes>1024*1024){session->result.store(static_cast<int>(WriteResult::badMaster));session->failures.fetch_add(1);return;}
 if(master->count>=3&&master->count<=64&&16+master->count*16<=master->bytes){
  const auto* tracks=reinterpret_cast<const Track*>(block+16);session->poseCount.store(tracks[2].count);session->poseFlags.store(tracks[2].flags);
 }
 const auto clock=session->clock.load();std::array<Pose14::Transform,Pose14::bones> sampled;
 Pose14::Sample(session->female,clock.time,sampled);
 auto applied=std::make_shared<AppliedPose>();applied->clock=clock;
 const auto result=Write({block,static_cast<std::size_t>(master->bytes)},session->mapping,sampled,clock.weight,&applied->pose,session->firstPerson,clock.time);
 session->result.store(static_cast<int>(result));
 if(result==WriteResult::ok){session->applied.store(applied,std::memory_order_release);session->writes.fetch_add(1,std::memory_order_release);}
 else session->failures.fetch_add(1);
}
template<std::size_t Index>
void Generate(RE::hkbGenerator* generator,const RE::hkbContext& context,const RE::hkbGeneratorOutput** children,RE::hkbGeneratorOutput& output,float offset){
 // The release publication precedes the vtable swap; each thunk owns its chain.
 (void)hookCount.load(std::memory_order_acquire);
 hooks[Index].previous(generator,context,children,output,offset);
 Apply(generator,context,output);
}
template<std::size_t... Index>constexpr auto MakeThunks(std::index_sequence<Index...>){return std::array<Fn,sizeof...(Index)>{&Generate<Index>...};}
constexpr auto thunks=MakeThunks(std::make_index_sequence<16>{});
bool Attach(RE::hkbGenerator* generator){
 if(!generator)return false;
 const auto table=*reinterpret_cast<const std::uintptr_t*>(generator);
 const auto count=hookCount.load(std::memory_order_acquire);
 for(std::size_t i=0;i<count;++i)if(hooks[i].table==table)return true;
 if(count==hooks.size())return false;
 const auto previous=*reinterpret_cast<const Fn*>(table+0x17*sizeof(void*));
 if(!previous)return false;
 hooks[count]={table,previous};hookCount.store(count+1,std::memory_order_release);
 REL::safe_write(table+0x17*sizeof(void*),reinterpret_cast<std::uintptr_t>(thunks[count]));
 const auto* type=generator->GetClassType();
 SKSE::log::info("Backstab08 | concrete-generator hook type={} slot=0x17 class-index={}",type&&type->name?type->name:"unknown",count);
 return true;
}
RE::hkbGenerator* AsGenerator(RE::hkReferencedObject* object){
 if(!object)return nullptr;
 const auto* type=object->GetClassType();
 for(unsigned depth=0;type&&depth<32;++depth,type=type->parent)
  if(type->name&&std::string_view(type->name)=="hkbGenerator")return static_cast<RE::hkbGenerator*>(object);
 return nullptr;
}
}
void Install(){
 installed=true;
 SKSE::log::info("Backstab08 | root-generator playback ready; concrete class bound on request source=Pose14");
}
bool Begin(RE::PlayerCharacter* player){
 if(!installed||!player||current.load())return false;
 RE::BSTSmartPointer<RE::BSAnimationGraphManager> manager;
 if(!player->GetAnimationGraphManager(manager)||!manager)return false;
 const auto* camera=RE::PlayerCamera::GetSingleton();
 if(!camera)return false;
 const bool first=camera->IsInFirstPerson();
 auto* view=player->Get3D(first);if(!view || (first && view==player->Get3D(false)))return false;
 auto session=std::make_shared<Session>();
 session->firstPerson=first;session->viewRoot=view;
 session->female=player->GetActorBase()&&static_cast<int>(player->GetActorBase()->GetSex())==1;
 RE::BSSpinLockGuard guard(manager->GetRuntimeData().updateLock);
 for(const auto& graph:manager->graphs){
  if(!graph || graph->holder!=player)continue;
  bool belongs=Descendant(graph->rootNode,view);
  if(first && !belongs) {
   // Graphs may expose a common scene parent. Check the actual bound bone nodes.
   for(const auto& bone:graph->boneNodes)if(bone.node && Descendant(bone.node,view)){belongs=true;break;}
  }
  if(!first && !belongs)continue;
  auto* character=&graph->characterInstance;
  auto* skeleton=character->setup?character->setup->animationSkeleton.get():nullptr;
  if(!skeleton||skeleton->bones.size()<99||skeleton->bones.size()>512||skeleton->parentIndices.size()!=skeleton->bones.size())continue;
  if(first) {
   // The first-person project can bind its scene outside rootNode, for example
   // during skeleton rebuilds. Its camera marker and exact hierarchy distinguish
   // the owned player viewmodel from the third-person character in that case.
   bool cameraMarker=false;
   for(const auto& bone:skeleton->bones){
    const char* name=bone.name.c_str();
    if(name && std::string_view(name)=="Camera1st [Cam1]"){cameraMarker=true;break;}
   }
   if(!cameraMarker)continue;
   if(!belongs) {
    auto* renderedHand=view->GetObjectByName(RE::BSFixedString("NPC R Hand [RHnd]"));
    if(!renderedHand)continue;
   }
   const bool valid=FirstPerson::MapArms(skeleton->bones.size(),
    [&](int i){return skeleton->bones[i].name.c_str();},
    [&](int i){return skeleton->parentIndices[i];},session->mapping);
   if(!valid){SKSE::log::warn("Backstab17 | 1P arm mapping rejected project={} bones={}",graph->projectName.c_str(),skeleton->bones.size());continue;}
  } else {
  session->mapping.fill(-1);
  for(std::size_t i=0;i<Pose14::bones;++i)for(int j=0;j<skeleton->bones.size();++j){
   const char* name=skeleton->bones[j].name.c_str();
   if(name&&std::string_view(name)==Pose14::names[i]){session->mapping[i]=j;break;}
  }
  bool valid=true;
  for(std::size_t i=0;i<Pose14::bones;++i){
   const int mapped=session->mapping[i],p=Pose14::parents[i];
   if(mapped<0||(p>=0&&skeleton->parentIndices[mapped]!=session->mapping[p])){valid=false;break;}
  }
  if(!valid){SKSE::log::error("Backstab08 | Pose14 bone mapping incompatible project={}",graph->projectName.c_str());continue;}
    }
  session->character=character;session->behavior=character->behaviorGraph.get();
  if(!session->behavior)continue;
  auto* rootTemplate=session->behavior->rootGenerator.get();
  const auto* nodes=session->behavior->activeNodes;
  if(!rootTemplate||!nodes||nodes->empty()||nodes->size()>32768){SKSE::log::error("Backstab08 | active root node list unavailable");continue;}
  const auto binding=ActiveRoot::Resolve<RE::hkbNode>(rootTemplate,*nodes);
  session->root=AsGenerator(binding.instance);
  if(!session->root||binding.ambiguous){
   SKSE::log::error("Backstab08 | active root mapping unavailable nodes={} matches={} ambiguous={} template-id={} template-name={}",nodes->size(),binding.matches,binding.ambiguous,rootTemplate->id,rootTemplate->name.c_str());
   continue;
  }
  if(!Attach(session->root))continue;
  SKSE::log::info("Backstab08 | active root resolved nodes={} matches={} template={:X} instance={:X} different={} template-id={} instance-id={} name={}",nodes->size(),binding.matches,reinterpret_cast<std::uintptr_t>(rootTemplate),reinterpret_cast<std::uintptr_t>(session->root),rootTemplate!=session->root,rootTemplate->id,session->root->id,rootTemplate->name.c_str());
  graphLease=graph;
  if(!first){originalFootIK=graph->doFootIK;graph->doFootIK=0;footOwned=true;}
  SKSE::log::info("Backstab17 | bound perspective={} project={} pose={} camera-written=false",first?"1P":"3P",graph->projectName.c_str(),first?"viewmodel arms and weapon":"full body");
  current.store(session,std::memory_order_release);
  const auto* rootType=session->root->GetClassType();
  SKSE::log::info("Backstab08 | Pose14 mapped pose project={} female={} root-type={} bound-from=activeNodes source-sha256={}",graph->projectName.c_str(),session->female,rootType&&rootType->name?rootType->name:"unknown",session->female?Pose14::femaleSourceHash:Pose14::maleSourceHash);
  return true;
 }
 SKSE::log::error("Backstab17 | requested player perspective graph unavailable");return false;
}
bool MatchesView(RE::PlayerCharacter* player,bool first){
 const auto s=current.load();return s && s->firstPerson==first && player && player->Get3D(first)==s->viewRoot;
}
void SetTime(float time,float weight){if(const auto session=current.load())session->clock.store({time,weight});if(graphLease&&footOwned)graphLease->doFootIK=0;}
bool HasOutput(){const auto session=current.load();return session&&session->writes.load(std::memory_order_acquire)>0;}
void Inspect(RE::PlayerCharacter* player){
 const auto session=current.load();if(!session||!graphLease||graphLease->holder!=player)return;
 const auto applied=session->applied.load(std::memory_order_acquire);if(!applied)return;
 const auto& expected=applied->pose;const auto time=applied->clock.time;
 float worstPosition=0,worstRotation=0;unsigned count=0;
 for(const auto i:{4,5,24,25,26,31,32,39,43}){
  if(session->firstPerson&&!FirstPerson::Arm(i))continue;
  const int mapped=session->mapping[i];if(mapped<0||static_cast<std::size_t>(mapped)>=graphLease->boneNodes.size())continue;
  auto* node=graphLease->boneNodes[mapped].node;if(!node)continue;++count;
  const auto& p=expected[i];const auto& t=node->local.translate;
  worstPosition=std::max(worstPosition,std::sqrt((t.x-p.t[0])*(t.x-p.t[0])+(t.y-p.t[1])*(t.y-p.t[1])+(t.z-p.t[2])*(t.z-p.t[2])));
  const auto [x,y,z,w]=std::array{p.q[0],p.q[1],p.q[2],p.q[3]};
  const float matrix[3][3]={{1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)},{2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)},{2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)}};
  for(int r=0;r<3;++r)for(int c=0;c<3;++c)worstRotation=std::max(worstRotation,std::abs(node->local.rotate.entry[r][c]-matrix[r][c]));
 }
 SKSE::log::info("Backstab08 | rendered-pose-probe source=Pose14+clearance08 joints={} sampled-time={:.4f} blend-weight={:.4f} max-local-position-error={:.5f} max-rotation-matrix-error={:.5f} root-calls={} writes={} failures={} last-result={} output-bytes={} tracks={} pose-count={} pose-flags={}",count,time,applied->clock.weight,worstPosition,worstRotation,session->rootCalls.load(),session->writes.load(),session->failures.load(),session->result.load(),session->outputBytes.load(),session->trackCount.load(),session->poseCount.load(),session->poseFlags.load());
}
void Reset(){
 const auto session=current.exchange(nullptr,std::memory_order_acq_rel);
 if(graphLease&&footOwned&&graphLease->doFootIK==0)graphLease->doFootIK=originalFootIK;
 footOwned=false;graphLease.reset();
 if(session)SKSE::log::info("Backstab08 | full-pose released calls={} owner-calls={} root-calls={} writes={} failures={} last-result={} output-bytes={} tracks={} pose-count={} pose-flags={} foot-IK-restored=true",session->calls.load(),session->ownerCalls.load(),session->rootCalls.load(),session->writes.load(),session->failures.load(),session->result.load(),session->outputBytes.load(),session->trackCount.load(),session->poseCount.load(),session->poseFlags.load());
}
}
