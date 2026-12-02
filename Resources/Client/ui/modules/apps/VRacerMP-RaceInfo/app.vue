<!--
  VRacerMP race info (B-2, Vracer look B-16): the place large, then label / value rows (total
  time, current lap, best lap, the track's server record in green with who set it, and a
  penalty row only when there is one), top left. A finish / DNF line appears once out.
  Lua sends display-ready text in the "VRacerMPRaceInfo" event; this app only renders it.
  The panel hugs its content and stays anchored to the top left of the app's box.
-->
<template>
  <div v-if="view.visible" class="vracermp-race-info">
    <div class="place">{{ view.place.number }}<span class="place-suffix">{{ view.place.suffix }}</span></div>
    <div class="rows">
      <template v-for="row in view.rows" :key="row.label">
        <span class="row-label">{{ row.label }}</span>
        <span class="row-value" :class="{ record: row.isRecord, penalty: row.isPenalty }">
          {{ row.value }}<span v-if="row.detail" class="row-detail">{{ row.detail }}</span>
        </span>
      </template>
    </div>
    <div v-if="view.finishText" class="finish">{{ view.finishText }}</div>
  </div>
</template>

<script setup>
import { onMounted, ref } from "vue"
import { useBridge } from "@/bridge"
import { useEvents } from "@/services/events"

const { api } = useBridge()
const events = useEvents()
const view = ref({ visible: false })

events.on("VRacerMPRaceInfo", (data) => {
  view.value = data || { visible: false }
})

function sendAction(action) {
  api.engineLua(`if vracerMP_main then vracerMP_main.handleUiAction(${api.serializeToLua({ action })}) end`)
}

onMounted(() => sendAction("refresh"))
</script>

<style scoped lang="scss">
@use "../VRacerMP-Theme/vracerTheme.scss" as *; // pasted in by tools/build.ps1 (B-16)

.vracermp-race-info {
  @include panel;
  position: absolute;
  top: 0;
  left: 0;
  max-width: 100%;
  display: grid;
  grid-template-columns: auto auto;
  column-gap: 1em;
  align-items: center;
  padding: 0.5em 0.8em;
  white-space: nowrap;
}

// The biggest thing on screen (guidelines: nothing else as big).
.place {
  @include display;
  font-size: 2.8em;
}

.place-suffix {
  font-size: 0.45em;
  vertical-align: top;
  margin-left: 0.05em;
}

.rows {
  display: grid;
  grid-template-columns: auto auto;
  column-gap: 1em;
  row-gap: 0.1em;
  align-items: baseline;
}

.row-label {
  @include label;
}

.row-value {
  @include data;
  text-align: right;

  &.record {
    color: $green;
  }

  &.penalty {
    color: $accent-text;
  }
}

.row-detail {
  margin-left: 0.5em;
  font-weight: 500;
  color: $silver;
}

.finish {
  @include display;
  grid-column: 1 / -1;
  margin-top: 0.3em;
  font-size: 1.2em;
}
</style>
