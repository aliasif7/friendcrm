export type LifeUpdateDraftInput = {
  updateType:
    | "new_job"
    | "promotion"
    | "anniversary"
    | "birthday"
    | "travel"
    | "other";
  summary: string;
  company?: string | null;
  role?: string | null;
  years?: number | null;
};

export type MessageDraftOption = {
  id: string;
  label: string;
  body: string;
};

export type MessageDraftsResult = {
  options: MessageDraftOption[];
  source: "ai" | "template";
};
