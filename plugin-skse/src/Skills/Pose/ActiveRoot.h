#pragma once
#include <cstddef>
namespace AoT::Pose {
namespace ActiveRoot {
template<class Node>struct Binding {Node* instance{};std::size_t matches{};bool ambiguous{};};
// Resolve by the template/clone pair provided by the live graph. Names and ids
// alone are not sufficient: referenced graphs can reuse both.
template<class Node,class Range>
Binding<Node> Resolve(Node* rootTemplate,const Range& nodes){
 Binding<Node> out;
 if(!rootTemplate)return out;
 for(const auto& info:nodes){
  if(info.nodeTemplate!=rootTemplate)continue;
  Node* instance=info.nodeClone?info.nodeClone:info.nodeTemplate;
  ++out.matches;
  if(out.instance&&out.instance!=instance)out.ambiguous=true;
  else out.instance=instance;
 }
 if(out.ambiguous)out.instance=nullptr;
 return out;
}
}
}  // namespace AoT::Pose
