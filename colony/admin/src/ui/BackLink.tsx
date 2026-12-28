import { Link, type LinkProps, useRouter, useRouterState } from "@tanstack/react-router";
import { type ReactNode, useEffect } from "react";

/** The path at each step of this visit, so Back knows where it would go. */
const trail: string[] = [];

export function useTrail() {
  const location = useRouterState({ select: (s) => s.location });
  useEffect(() => {
    trail[location.state.__TSR_index] = location.pathname;
  }, [location]);
}

/**
 * Goes back through history, which keeps the list's filters, when the list is what is there.
 * With ``anywhere`` any earlier page of this visit will do. Otherwise it is a plain link.
 */
export function BackLink({
  anywhere,
  children,
  ...link
}: LinkProps & { anywhere?: boolean; children: ReactNode }) {
  const router = useRouter();
  const target = router.buildLocation(link as Parameters<typeof router.buildLocation>[0]).pathname;
  return (
    <Link
      {...link}
      className="back"
      onClick={(event) => {
        if (event.ctrlKey || event.metaKey || event.shiftKey) return;
        const index = router.history.location.state.__TSR_index;
        if (index > 0 && (anywhere || trail[index - 1] === target)) {
          event.preventDefault();
          router.history.back();
        }
      }}
    >
      {children}
    </Link>
  );
}
