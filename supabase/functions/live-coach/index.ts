import { handleCoach } from "./coach.ts";

Deno.serve((request) => handleCoach(request));
