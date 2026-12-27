import { useInfiniteQuery, useMutation, useQueryClient } from "@tanstack/react-query";

/** A change on the server. Success or not, what we show is fetched again. */
export function useAction<V, R>(action: (values: V) => Promise<R>, done?: (result: R) => void) {
  const client = useQueryClient();
  return useMutation({
    mutationFn: action,
    onSuccess: (result) => done?.(result),
    // Also after a failure, so "changed by someone else" shows the latest.
    onSettled: () => client.invalidateQueries(),
  });
}

export function usePaged<T>(
  key: unknown[],
  fetchPage: (before: string | undefined) => Promise<{ items: T[]; next_before?: string | null }>,
  first?: string,
) {
  return useInfiniteQuery({
    queryKey: key,
    queryFn: ({ pageParam }) => fetchPage(pageParam),
    initialPageParam: first,
    getNextPageParam: (page) => page.next_before ?? undefined,
  });
}
