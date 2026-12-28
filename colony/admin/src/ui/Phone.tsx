/** An Indian mobile number in two halves, tapped to call. */
export function Phone({ number }: { number?: string | null }) {
  if (!number) return null;
  return (
    <a className="nowrap" href={`tel:${number}`}>
      {number.replace(/^\+91(\d{5})(\d{5})$/, "+91 $1 $2")}
    </a>
  );
}
