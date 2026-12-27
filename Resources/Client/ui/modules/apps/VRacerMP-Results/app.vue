<!--
  VRacerMP results (FIN-5): final standings. They open once our finish banner is gone (B-19)
  and close with the Close button, the bindable results key, after 30 s, or when a new race
  starts (B-6). While closed, holding the results key shows them again (B-19).
  Our own row is highlighted (B-7). Vracer look (B-16): the winner's row has a checkered edge,
  ours a red left rule, DNF rows are grey and the race's fastest lap is green. Lua sends { title, rows, closeText } in "VRacerMPResults".
  Every row, the header included, uses the same fixed column grid (in rem, so the header's
  smaller font does not shrink its columns): the columns always line up (B-2).
-->
<template>
  <div v-if="view.visible" class="vracermp-results">
    <div class="title">{{ view.title }}</div>

    <div class="table">
      <div class="row header">
        <span class="col-position">Pos</span>
        <span class="col-name">Name</span>
        <span class="col-time">Time</span>
        <span class="col-penalty">Penalties</span>
        <span class="col-time">Total</span>
        <span class="col-gap">Gap</span>
        <span class="col-time">Best lap</span>
        <span class="col-status">Status</span>
      </div>
      <div
        v-for="row in view.rows"
        :key="row.position + row.name"
        class="row"
        :class="{ dnf: !row.isFinished, winner: row.position === '1', me: row.isMe }"
      >
        <span class="col-position">{{ row.position }}</span>
        <span class="col-name">{{ row.name }}</span>
        <span class="col-time">{{ row.rawTime }}</span>
        <span class="col-penalty">{{ row.penaltyTime }}</span>
        <span class="col-time col-total">{{ row.totalTime }}</span>
        <span class="col-gap">{{ row.gapToWinner }}</span>
        <span class="col-time" :class="{ fastest: row.hasFastestLap }">{{ row.bestLap }}</span>
        <span class="col-status">{{ row.status }}</span>
      </div>
    </div>

    <div class="buttons">
      <span v-if="view.closeText" class="close-text">{{ view.closeText }}</span>
      <BngButton accent="custom_old" class="vr-primary" @click="sendAction('closeResults')">Close</BngButton>
    </div>
  </div>
</template>

<script setup>
import { onMounted, ref } from "vue"
import { useBridge } from "@/bridge"
import { useEvents } from "@/services/events"
import { BngButton } from "@/common/components/base"

const { api } = useBridge()
const events = useEvents()
const view = ref({ visible: false })

events.on("VRacerMPResults", (data) => {
  view.value = data || { visible: false }
})

function sendAction(action, details = {}) {
  const payload = api.serializeToLua({ ...details, action })
  api.engineLua(`if vracerMP_main then vracerMP_main.handleUiAction(${payload}) end`)
}

onMounted(() => sendAction("refresh"))
</script>

<style scoped lang="scss">
@use "../VRacerMP-Theme/vracerTheme.scss" as *; // pasted in by tools/build.ps1 (B-16)

.vracermp-results {
  @include clickable-panel;
  width: 100%;
  height: 100%;
  display: flex;
  flex-direction: column;
  gap: 0.6em;
  padding: 0.9em 1em;
  box-shadow: 0 12px 28px -4px rgba(0, 0, 0, 0.8);
}

.title {
  @include display;
  font-size: 1.5em;
}

.table {
  flex: 1;
  overflow-y: auto;
  display: flex;
  flex-direction: column;
}

// Pos, Name, Time, Penalties, Total, Gap, Best lap, Status: one grid for every row, header
// included, in rem so the header's smaller font cannot shrink its columns (B-2).
$results-columns: 2rem minmax(0, 1fr) 6.4rem 5.4rem 6.4rem 5.4rem 6.4rem 6.5rem;

.row {
  position: relative;
  display: grid;
  grid-template-columns: $results-columns;
  align-items: center;
  column-gap: 0.6rem;
  padding: 0.35em 0.5em;
  border-bottom: 1px solid $hud-line;
  font-variant-numeric: tabular-nums;

  &.header {
    @include label;
  }

  // A checkered strip at the winner's left edge: the finish moment.
  &.winner::before {
    content: "";
    position: absolute;
    left: 0;
    top: 4px;
    bottom: 4px;
    width: 6px;
    background-color: $white;
    background-image: conic-gradient($black 25%, transparent 0 50%, $black 0 75%, transparent 0);
    background-size: 6px 6px;
  }

  &.me {
    background: $hud-row;
    box-shadow: inset 3px 0 0 $red;
    font-weight: 700;
  }

  &.dnf {
    color: $silver;
  }
}

.row:not(.header) .col-position {
  @include display;
  padding-left: 0.3em;
}

.col-name { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.col-time { text-align: right; }
.col-gap { text-align: right; color: $silver; }
.col-penalty { text-align: right; color: $accent-text; }
.col-total { font-weight: 700; }
.col-status { text-align: right; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.fastest { color: $green; }

.buttons {
  display: flex;
  align-items: center;
  justify-content: flex-end;
  gap: 0.75em;
}

.close-text {
  color: $silver;
  font-variant-numeric: tabular-nums;
}

.vr-primary {
  @include button-primary;
}
</style>
