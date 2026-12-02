<!--
  VRacerMP countdown (START-4, Vracer look B-16): each number comes in from 120% and fades.
  Lua decides the timing and sends { text, animationKey, isGo } in "VRacerMPCountdown";
  a new animationKey restarts the animation.
-->
<template>
  <div class="vracermp-countdown">
    <div
      v-if="view.visible"
      :key="view.animationKey"
      class="countdown-text"
      :class="{ go: view.isGo }"
    >{{ view.text }}</div>
  </div>
</template>

<script setup>
import { onMounted, ref } from "vue"
import { useBridge } from "@/bridge"
import { useEvents } from "@/services/events"

const { api } = useBridge()
const events = useEvents()
const view = ref({ visible: false })

events.on("VRacerMPCountdown", (data) => {
  view.value = data || { visible: false }
})

onMounted(() => {
  api.engineLua(`if vracerMP_main then vracerMP_main.handleUiAction(${api.serializeToLua({ action: "refresh" })}) end`)
})
</script>

<style scoped lang="scss">
@use "../VRacerMP-Theme/vracerTheme.scss" as *; // pasted in by tools/build.ps1 (B-16)

.vracermp-countdown {
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  justify-content: center;
  pointer-events: none;
}

// White numbers, green GO (B-16). Each comes in from 120% to 100% in the first 0.2 s.
.countdown-text {
  @include display;
  font-size: 9em;
  line-height: 1;
  color: $white;
  text-shadow: $hud-shadow;
  animation: countdown-number 1s ease-out forwards;

  &.go {
    color: $green;
    animation: countdown-go 1.2s ease-out forwards;
  }
}

@keyframes countdown-number {
  0% { transform: scale(1.2); opacity: 0; }
  20% { transform: scale(1); opacity: 1; }
  80% { transform: scale(1); opacity: 1; }
  100% { transform: scale(0.95); opacity: 0.2; }
}

@keyframes countdown-go {
  0% { transform: scale(1.2); opacity: 0; }
  17% { transform: scale(1); opacity: 1; }
  75% { transform: scale(1); opacity: 1; }
  100% { transform: scale(1.1); opacity: 0; }
}
</style>
