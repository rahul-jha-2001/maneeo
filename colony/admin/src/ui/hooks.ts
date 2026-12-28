import { useInfiniteQuery, useMutation, useQueryClient } from "@tanstack/react-query";

import { say } from "./status";

/**
 * A change on the server. Success or not, what we show is fetched again. ``said`` confirms it
 * under the page heading.
 */
export function useAction<V, R>(
  action: (values: V) => Promise<R>,
  done?: (result: R) => void,
  said?: string,
) {
  const client = useQueryClient();
  return useMutation({
    mutationFn: (values: V) => {
      say("");
      return action(values);
    },
    onSuccess: (result) => {
      done?.(result);
      if (said) say(said);
    },
    // Also after a failure, so "changed by someone else" shows the latest.
    onSettled: () => client.invalidateQueries(),
  });
}

export function usePaged<T>(
  key: unknown[],
  fetchPage: (before: string | undefined) => Promise<{ items: T[]; next_before?: string | null }>,
) {
  return useInfiniteQuery({
    queryKey: key,
    queryFn: ({ pageParam }) => fetchPage(pageParam),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (page) => page.next_before ?? undefined,
  });
}
