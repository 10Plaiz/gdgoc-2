import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import AuthLayout from "@/app/(auth)/layout";

describe("Vitest + React Testing Library setup", () => {
  it("renders a component imported via the @/* path alias", () => {
    render(
      <AuthLayout>
        <main>GDGoC Mapua</main>
      </AuthLayout>,
    );

    expect(screen.getByRole("main").textContent).toBe("GDGoC Mapua");
  });
});
