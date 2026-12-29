import { useInfiniteQuery, useMutation, useQuery, useQueryClient } from "@tanstack/react-query";

import type { Request } from "../api/client";
import { api } from "../session";

export function useGet<T>(
  path: string | null,
  query?: Request["query"],
  refetchInterval?: number | false | ((query: { state: { data: T | undefined } }) => number | false),
) {
  return useQuery({
    queryKey: [path, query],
    queryFn: () => api<T>(path!, { query }),
    enabled: path !== null,
    refetchInterval,
  });
}

type Page<T> = { items: T[]; next_before?: string | null };

export function usePages<T>(path: string | null, query?: Request["query"]) {
  const result = useInfiniteQuery({
    queryKey: [path, query, "pages"],
    queryFn: ({ pageParam }) => api<Page<T>>(path!, { query: { ...query, before: pageParam } }),
    initialPageParam: null as string | null,
    getNextPageParam: (last) => last.next_before ?? undefined,
    enabled: path !== null,
  });
  return { ...result, items: result.data?.pages.flatMap((p) => p.items) ?? [] };
}

/** Sends a change, then fetches everything on screen again, also after a failure. */
export function useSend<V = void, T = unknown>(send: (value: V) => Promise<T>) {
  const client = useQueryClient();
  return useMutation({
    mutationFn: send,
    onSettled: () => client.invalidateQueries(),
  });
}
