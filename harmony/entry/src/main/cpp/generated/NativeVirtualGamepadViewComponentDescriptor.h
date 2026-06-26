/**
 * Hand-written RNOH descriptor for the Harmony native virtual gamepad view.
 */

#pragma once

#include <react/renderer/core/ConcreteComponentDescriptor.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/components/view/ViewShadowNode.h>

namespace facebook {
namespace react {

constexpr char NativeVirtualGamepadViewComponentName[] = "NativeVirtualGamepadView";

class NativeVirtualGamepadViewProps : public ViewProps {
  public:
    NativeVirtualGamepadViewProps() = default;

    NativeVirtualGamepadViewProps(
        const PropsParserContext &context,
        const NativeVirtualGamepadViewProps &sourceProps,
        const RawProps &rawProps)
        : ViewProps(context, sourceProps, rawProps) {}
};

using NativeVirtualGamepadViewShadowNode = ConcreteViewShadowNode<
    NativeVirtualGamepadViewComponentName,
    NativeVirtualGamepadViewProps,
    ViewEventEmitter>;

class NativeVirtualGamepadViewComponentDescriptor final
    : public ConcreteComponentDescriptor<NativeVirtualGamepadViewShadowNode> {
  public:
    NativeVirtualGamepadViewComponentDescriptor(ComponentDescriptorParameters const &parameters)
        : ConcreteComponentDescriptor(parameters) {}
};

} // namespace react
} // namespace facebook
