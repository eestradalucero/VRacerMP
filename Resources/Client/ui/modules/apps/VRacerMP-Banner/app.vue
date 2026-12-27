<!--
  VRacerMP finish banner (B-19): "FINISHED 1st" (the place in green, small suffix) or a white
  "DNF" where the countdown shows, when our race ends. A drag run (B-21) shows "WINNER", its
  time or "FALSE START", with a smaller line under it. Lua sends { title, place, isDnf,
  isTitleGreen, subtitle: { text, isGreen }, animationKey } in "VRacerMPBanner" and hides it after 4 s (FinishBanner.DISPLAY_SECONDS);
  a new animationKey restarts the animation. Tuned in experiments/previews/finishBanner.html:
    pop in   0.2 s: opacity 0 -> 1, exponential (strength 5.5);
             scale 0.22 -> 1.15 at 85% -> 1.0
    stay     3 s
    fade out 0.8 s
-->
<template>
  <div class="vracermp-banner">
    <div v-if="view.visible" :key="view.animationKey" class="banner-fade-out">
      <div class="banner-text">
        <span :class="{ green: view.isTitleGreen }">{{ view.title }}</span> <span v-if="view.place" class="place">{{ view.place.number }}<span class="suffix">{{ view.place.suffix }}</span></span>
        <div v-if="view.subtitle" class="subtitle" :class="{ green: view.subtitle.isGreen }">{{ view.subtitle.text }}</div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { onMounted, ref } from "vue"
import { useBridge } from "@/bridge"
import { useEvents } from "@/services/events"

const { api } = useBridge()
const events = useEvents()
const view = ref({ visible: false })

events.on("VRacerMPBanner", (data) => {
  view.value = data || { visible: false }
})

onMounted(() => {
  api.engineLua(`if vracerMP_main then vracerMP_main.handleUiAction(${api.serializeToLua({ action: "refresh" })}) end`)
})
</script>

<style scoped lang="scss">
@use "../VRacerMP-Theme/vracerTheme.scss" as *; // pasted in by tools/build.ps1 (B-16)

.vracermp-banner {
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  justify-content: center;
  pointer-events: none;
}

// Fades out over the last 0.8 s of the 4 s.
.banner-fade-out {
  animation: banner-fade-out 0.8s linear 3.2s forwards;
}

.banner-text {
  @include display;
  font-size: 7.5em; // 120 px on a 1920x1080 screen
  white-space: nowrap;
  text-align: center;
  color: $white;
  text-shadow: $hud-shadow;
  animation: banner-fade-in 0.2s linear both, banner-scale-in 0.2s both;

  .place,
  .green { color: $green; }

  .subtitle {
    font-size: 0.42em;
    margin-top: 0.25em;
  }

  .suffix {
    font-size: 0.55em;
    vertical-align: 0.62em;
    margin-left: 0.04em;
  }
}

// Exponential ease-out (strength 5.5), sampled: (1 - 2^(-5.5 t)) / (1 - 2^-5.5).
@keyframes banner-fade-in {
  0% { opacity: 0; }
  10% { opacity: 0.324; }
  20% { opacity: 0.546; }
  30% { opacity: 0.697; }
  40% { opacity: 0.8; }
  60% { opacity: 0.919; }
  80% { opacity: 0.974; }
  100% { opacity: 1; }
}

// Grows past full size, peaking at 1.15 at 85%, then settles at 1.
@keyframes banner-scale-in {
  0% { transform: scale(0.22); animation-timing-function: cubic-bezier(0.5, 1, 0.89, 1); }  // ease-out quad
  85% { transform: scale(1.15); animation-timing-function: cubic-bezier(0.37, 0, 0.63, 1); } // ease-in-out sine
  100% { transform: scale(1); }
}

@keyframes banner-fade-out {
  from { opacity: 1; }
  to { opacity: 0; }
}
</style>
