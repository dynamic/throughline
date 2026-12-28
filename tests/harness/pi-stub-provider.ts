// Test-only Pi extension for tests/harness/pi.sh: a scripted model, so the Pi
// leg runs with no API key and no tokens. It registers a provider backed by
// pi-ai's faux provider with two queued replies: a bash tool call that runs
// `echo throughline-probe`, then a short text answer that ends the turn.
import { fauxAssistantMessage, fauxProvider, fauxText, fauxToolCall } from "@earendil-works/pi-ai";

export default function (pi: { registerProvider: (provider: unknown) => void }): void {
	const faux = fauxProvider({ provider: "throughline-stub", models: [{ id: "stub" }] });
	faux.setResponses([
		fauxAssistantMessage([fauxToolCall("bash", { command: "echo throughline-probe" })], { stopReason: "toolUse" }),
		fauxAssistantMessage([fauxText("done")]),
	]);
	pi.registerProvider(faux.provider);
}
