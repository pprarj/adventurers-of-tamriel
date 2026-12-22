#pragma once
#include <cstddef>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace ArrowBarrage {
// Pre-create ordinary visual nodes before cloning geometry. Actor-only nodes
// (including flattened bone caches) must never run their native Clone methods.
template <class Node, class Children, class IsGeometry, class PlainFactory, class GeometryFactory, class Attach>
bool BuildVisualCloneGraph(Node* root, Children children, IsGeometry isGeometry,
                           PlainFactory plainFactory, GeometryFactory geometryFactory,
                           Attach attach, std::vector<std::pair<Node*, Node*>>& pairs,
                           std::size_t limit = 16384)
{
    pairs.clear();
    if (!root) return false;
    std::vector<Node*> pending{root}, order;
    std::unordered_set<Node*> visited;
    std::unordered_map<Node*, Node*> parents, copies;
    bool valid = true;
    while (!pending.empty()) {
        auto* source = pending.back();
        pending.pop_back();
        if (!visited.insert(source).second) continue;
        if (order.size() >= limit) return false;
        order.push_back(source);
        children(source, [&](Node* child) {
            if (!child) return;
            if (child == root) { valid = false; return; }
            auto [it, inserted] = parents.emplace(child, source);
            if (!inserted && it->second != source) { valid = false; return; }
            pending.push_back(child);
        });
        if (!valid) return false;
    }
    for (auto* source : order)
        if (!isGeometry(source)) {
            auto* copy = plainFactory(source);
            if (!copy || copy == source) return false;
            copies.emplace(source, copy);
        }
    for (auto* source : order)
        if (isGeometry(source)) {
            auto* copy = geometryFactory(source);
            if (!copy || copy == source) return false;
            copies.emplace(source, copy);
        }
    for (auto* source : order) {
        if (source != root) {
            auto parentEntry = parents.find(source);
            if (parentEntry == parents.end() || !attach(copies.at(parentEntry->second), copies.at(source))) return false;
        }
        pairs.emplace_back(source, copies.at(source));
    }
    return true;
}
}
