import Phaser from "phaser";
import type { Production } from "../core/types";
import { DialogueBox } from "../components/DialogueBox";
import { renderEnvironment } from "../components/Environment";
import { PixelActor } from "../components/PixelActor";
import { PresentationLayer } from "../components/PresentationLayer";
import { DeterministicDirector } from "./DeterministicDirector";
import { Director } from "./Director";

export interface FactorySceneOptions {
  deterministic?: boolean;
  renderTextInCanvas?: boolean;
  onReady?: (scene: FactoryScene) => void;
}

export class FactoryScene extends Phaser.Scene {
  private readonly actors = new Map<string, PixelActor>();
  private deterministicDirector?: DeterministicDirector;

  constructor(
    private readonly production: Production,
    private readonly options: FactorySceneOptions = {}
  ) {
    super({ key: "factory" });
  }

  create(): void {
    this.actors.clear();
    const { width, height } = this.production.canvas;
    this.cameras.main.setBackgroundColor(0x0d1120);
    this.cameras.main.setRoundPixels(true);

    renderEnvironment(this, this.production.environment, width, height);

    for (const definition of this.production.actors) {
      const actor = new PixelActor(
        this,
        definition.id,
        definition.archetype,
        definition.x,
        definition.y,
        definition.scale ?? 1,
        definition.facing ?? "right",
        definition.pose ?? "idle"
      );
      this.actors.set(definition.id, actor);
    }

    const dialogue = new DialogueBox(this, width, height);
    const presentation = new PresentationLayer(this, width, height);

    if (this.options.deterministic) {
      this.deterministicDirector = new DeterministicDirector(
        this,
        this.production,
        this.actors,
        dialogue,
        presentation,
        this.options.renderTextInCanvas ?? true
      );
      this.deterministicDirector.renderAt(0);
    } else {
      new Director(
        this,
        this.production,
        this.actors,
        dialogue,
        presentation
      ).start();
    }

    this.options.onReady?.(this);
  }

  renderAt(seconds: number): void {
    if (!this.deterministicDirector) {
      throw new Error("renderAt() is only available in deterministic render mode.");
    }
    this.deterministicDirector.renderAt(seconds);
  }

  actorPosition(id: string): { x: number; y: number; visualHeight: number } | null {
    const actor = this.actors.get(id);
    return actor ? { x: actor.x, y: actor.y, visualHeight: actor.getVisualHeight() } : null;
  }
}
