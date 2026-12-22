#pragma once
#include "Pose14.h"
#include "PoseBlend.h"
#include "FirstPersonArms.h"
#include <cstdint>
#include <cstring>
#include <span>
namespace AoT::Pose {
namespace FullPose14 {
// Skyrim output-track layout, independently described from the public RE headers.
// Pose data is owned by the current generator invocation, never by actor scene nodes.
struct Track {std::int16_t capacity,count,offset,stride;float weight;std::uint8_t flags,type,pad[2];};
struct Master {std::int32_t bytes,count;std::uint8_t pad[8];};
static_assert(sizeof(Track)==16&&sizeof(Master)==16);
enum class WriteResult {ok,nullData,badMaster,badPose,shortPose,badMapping,badWeight};
constexpr bool ThirdPersonViewTrack(std::size_t index) {
 // Look, Translate, and Rotate helpers have no deformation children.
 // In tight spaces, the third-person camera can follow AnimObjectA.
 // The animation-object markers are separate from the weapon and body chains.
 // Camera3rd is a separate skeletal root and Camera Control inherits model yaw.
 return index==1 || index==2 || index==3 || index==33 || index==34 || index==97 || index==98;
}
inline WriteResult Write(std::span<std::byte> memory,const std::array<int,Pose14::bones>& map,const std::array<Pose14::Transform,Pose14::bones>& pose,float weight=1.f,std::array<Pose14::Transform,Pose14::bones>* applied=nullptr,bool firstPerson=false,float time=0.f,bool rightOnly=false,bool preserveThirdPersonCamera=false){
 if(!std::isfinite(weight)||weight<0||weight>1)return WriteResult::badWeight;
 if(memory.size()<sizeof(Master))return WriteResult::badMaster;
 auto* master=reinterpret_cast<Master*>(memory.data());
 if(master->bytes<16||static_cast<std::size_t>(master->bytes)>memory.size()||master->count<3||master->count>64||
    16u+static_cast<unsigned>(master->count)*16u>static_cast<unsigned>(master->bytes))return WriteResult::badMaster;
 auto* tracks=reinterpret_cast<Track*>(memory.data()+16);auto& p=tracks[2];
 if(p.type!=1||p.stride!=48||(p.flags&6)||p.count<=0||p.count>512||p.capacity<p.count||p.offset<16+master->count*16||
    static_cast<std::size_t>(p.offset)+static_cast<std::size_t>(p.count)*48>static_cast<std::size_t>(master->bytes))return WriteResult::badPose;
 if(p.count<static_cast<int>(Pose14::bones))return WriteResult::shortPose;
 for(int i=0;i<static_cast<int>(map.size());++i) {
  if(firstPerson && !FirstPerson::Arm(i) && !FirstPerson::Chain(i) && i!=0) continue;
  if(map[i]<0||map[i]>=p.count)return WriteResult::badMapping;
 }
 auto armPose=pose;
 if(firstPerson) {
  auto spine=FirstPerson::identity;
  for(int i:{2,3,4,24,25,26}) {
   Pose14::Transform segment;
   std::memcpy(&segment,memory.data()+p.offset+map[i]*48,48);
   if(!FirstPerson::Rigid(segment))return WriteResult::badPose;
   spine=FirstPerson::Compose(spine,segment);
  }
  FirstPerson::Retarget(armPose,spine,time);
 }
 for(std::size_t i=0;i<map.size();++i){
  if(firstPerson && !(rightOnly?FirstPerson::RightArm(static_cast<int>(i)):FirstPerson::Arm(static_cast<int>(i))))continue;
  if(!firstPerson && preserveThirdPersonCamera && ThirdPersonViewTrack(i))continue;
  auto* destination=memory.data()+p.offset+map[i]*48;Pose14::Transform base;
  std::memcpy(&base,destination,48);const auto final=Pose14::Blend(base,firstPerson?armPose[i]:pose[i],weight);
  if(applied)(*applied)[i]=final;
  if(weight>0)std::memcpy(destination,&final,48);
 }
 // Weight zero preserves the live graph byte-for-byte, including IK controls.
 if(weight==0)return WriteResult::ok;
 p.weight=1.f;p.flags&=static_cast<std::uint8_t>(~1u);
 // Do not let an IK control track reconstruct the resting limb after this final pose.
 if(!firstPerson)for(const int index:{12,14,15,16,17,18,19,20,21})if(index<master->count)tracks[index].weight=0.f;
 return WriteResult::ok;
}
}
}  // namespace AoT::Pose
