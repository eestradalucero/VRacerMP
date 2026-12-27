<!--
  VRacerMP laps (B-2, Vracer look B-16): the lap count large ("2/3", the total smaller; on the
  last lap the label says "Final lap" in red) and the Retire button (FIN-8), top right. Retire
  swaps the row for a confirmation in place; it grows to the left, since the panel is anchored
  to the top right of the app's box. An unanswered confirmation goes away after 5 s.
  Lua sends { lapLabel, currentLapText, totalLapsText, isFinalLap, canRetire } in "VRacerMPLaps".
-->
<template>
  <div v-if="view.visible" class="vracermp-laps">
    <template v-if="!isConfirmingRetire">
      <span class="lap-label" :class="{ final: view.isFinalLap }">{{ view.lapLabel }}</span>
      <span class="lap-count">{{ view.currentLapText }}<span class="lap-total">{{ view.totalLapsText }}</span></span>
      <BngButton v-if="view.canRetire" accent="custom_old" class="vr-secondary" @click="askToRetire">
        Retire
      </BngButton>
    </template>
    <template v-else>
      <span class="retire-question">Retire from the race? You'll be DNF.</span>
      <BngButton accent="custom_old" class="vr-primary" @click="confirmRetire">Yes, retire</BngButton>
      <BngButton accent="custom_old" class="vr-secondary" @click="cancelRetire">Cancel</BngButton>
    </template>
  </div>
</template>

<script setup>
import { onMounted, onUnmounted, ref } from "vue"
import { useBridge } from "@/bridge"
import { useEvents } from "@/services/events"
import { BngButton } from "@/common/components/base"

// An unanswered confirmation goes away by itself, so a stray click never retires anyone.
const CONFIRM_SECONDS = 5

const { api } = useBridge()
const events = useEvents()
const view = ref({ visible: false })
const isConfirmingRetire = ref(false)
let confirmTimer = null

function sendAction(action) {
  api.engineLua(`if vracerMP_main then vracerMP_main.handleUiAction(${api.serializeToLua({ action })}) end`)
}

function cancelRetire() {
  isConfirmingRetire.value = false
  clearTimeout(confirmTimer)
}

function askToRetire() {
  isConfirmingRetire.value = true
  clearTimeout(confirmTimer)
  confirmTimer = setTimeout(cancelRetire, CONFIRM_SECONDS * 1000)
}

function confirmRetire() {
  cancelRetire()
  sendAction("retire")
}

events.on("VRacerMPLaps", (data) => {
  view.value = data || { visible: false }
  if (!view.value.canRetire) cancelRetire()
})

onMounted(() => sendAction("refresh"))
onUnmounted(() => clearTimeout(confirmTimer))
</script>

<style scoped lang="scss">
@use "../VRacerMP-Theme/vracerTheme.scss" as *; // pasted in by tools/build.ps1 (B-16)

.vracermp-laps {
  @include clickable-panel;
  position: absolute;
  top: 0;
  right: 0;
  max-width: 100%;
  display: flex;
  align-items: center;
  gap: 0.7em;
  padding: 0.35em 0.6em;
  white-space: nowrap;
}

.lap-label {
  @include label;

  &.final {
    color: $accent-text;
  }
}

// The second-biggest thing on screen, after the place in the race info.
.lap-count {
  @include display;
  font-size: 2em;
  font-variant-numeric: tabular-nums;
}

.lap-total {
  font-size: 0.6em;
  color: $silver;
}

.retire-question {
  font-weight: 700;
}

.vr-primary {
  @include button-primary;
}

.vr-secondary {
  @include button-secondary;
}
</style>
