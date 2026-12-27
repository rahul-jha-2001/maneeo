import { Link } from "@tanstack/react-router";

import { useSociety } from "../shell/society";

/** Wherever someone is named, the name opens their page. */
export function PersonLink({ id, name }: { id?: string | null; name: string }) {
  const { society } = useSociety();
  if (!id) return <>{name}</>;
  return (
    <Link to="/p/$societyId/people/$userId" params={{ societyId: society.id, userId: id }}>
      {name}
    </Link>
  );
}
