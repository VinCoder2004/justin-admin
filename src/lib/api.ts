import { supabase } from "./supabase";

export type Category = "Tops" | "Bottoms" | "Outerwear";
export type Product = { id: number; name: string; category: Category; description: string; price: number; stock: number; status: "Active" | "Inactive"; image: string; sold: number; updated: string; variants: { id: number; size: string; stock: number }[] };
export type Order = { dbId: number; ts: string; id: string; customer: string; initials: string; items: { product: string; quantity: number; price: number; category?: string }[]; date: string; payment: "Paid" | "Pending"; method: string; status: "Completed" | "Packing" | "Pending" | "Cancelled" };
export type Customer = { name: string; email: string; phone: string; initials: string; joined: string; status: "Active" | "Inactive" };

const TZ = "Asia/Manila";
const DAY = 864e5;
const day = (x: Date) => x.toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric", timeZone: TZ });
const time = (x: Date) => x.toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit", timeZone: TZ });
export const fmtDay = day;
export const fmtDate = (s: string) => `${day(new Date(s))} · ${time(new Date(s))}`;
const fmtUpdated = (s: string) => { const x = new Date(s), t = new Date(); return day(x) === day(t) ? `Today, ${time(x)}` : day(x) === day(new Date(t.getTime() - DAY)) ? "Yesterday" : day(x); };
export const matchDay = (date: string, f: string) => f === "All Dates" || date.startsWith(day(f === "Today" ? new Date() : new Date(Date.now() - DAY)));
export const initials = (n: string) => n.split(" ").filter(Boolean).map(w => w[0]).slice(0, 2).join("").toUpperCase();
const total = (o: Order) => o.items.reduce((s, i) => s + i.price * i.quantity, 0);

const toProduct = (r: any, sold = 0): Product => ({ id: r.id, name: r.name, category: r.category, description: r.description ?? "", price: Number(r.price), stock: r.stock, status: r.status, image: r.image ?? "", sold, updated: fmtUpdated(r.updated_at), variants: r.product_variants ?? [] });

export async function fetchAll() {
  const [p, o, c] = await Promise.all([
    supabase.from("products").select("*, product_variants(id,size,stock)").order("id").order("id", { referencedTable: "product_variants" }),
    supabase.from("orders").select("id,order_no,payment,method,status,created_at,customers(name),order_items(product_name,quantity,price,products(category))").order("created_at", { ascending: false }).limit(1000),
    supabase.from("customers").select("*").order("name"),
  ]);
  for (const r of [p, o, c]) if (r.error) throw r.error;
  const orders: Order[] = (o.data as any[]).map(r => { const name = r.customers?.name ?? "Deleted customer"; return { dbId: r.id, ts: r.created_at, id: r.order_no, customer: name, initials: initials(name), date: fmtDate(r.created_at), payment: r.payment, method: r.method, status: r.status, items: r.order_items.map((i: any) => ({ product: i.product_name, quantity: i.quantity, price: Number(i.price), category: i.products?.category })) }; });
  const sold = new Map<string, number>();
  orders.filter(x => x.status !== "Cancelled").forEach(x => x.items.forEach(i => sold.set(i.product, (sold.get(i.product) ?? 0) + i.quantity)));
  const products = (p.data as any[]).map(r => toProduct(r, sold.get(r.name) ?? 0));
  const customers: Customer[] = (c.data as any[]).map(r => ({ name: r.name, email: r.email, phone: r.phone ?? "", initials: initials(r.name), joined: day(new Date(r.joined_at + "T00:00:00")), status: r.status }));
  return { products, orders, customers };
}

export async function upsertProduct(p: Partial<Product>) {
  const row = { name: p.name, category: p.category, description: p.description ?? "", price: p.price, stock: p.stock ?? 0, status: p.status ?? "Active", image: p.image, updated_at: new Date().toISOString() };
  if (p.id) delete (row as any).stock; // stock is edited per size
  const q = p.id ? supabase.from("products").update(row).eq("id", p.id) : supabase.from("products").insert(row);
  const { data, error } = await q.select().single();
  if (error) throw error;
  return toProduct(data);
}
export async function setSizeStocks(rows: { id: number; stock: number }[]) {
  const res = await Promise.all(rows.map(r => supabase.from("product_variants").update({ stock: r.stock }).eq("id", r.id)));
  const bad = res.find(r => r.error); if (bad?.error) throw bad.error;
}
export async function deleteProduct(id: number) { const { error } = await supabase.from("products").delete().eq("id", id); if (error) throw error; }
export async function setStock(id: number, stock: number) { const { error } = await supabase.from("products").update({ stock, updated_at: new Date().toISOString() }).eq("id", id); if (error) throw error; }
export async function setOrderStatus(id: number, status: string) { const { error } = await supabase.from("orders").update({ status, ...(status === "Completed" ? { payment: "Paid" } : {}) }).eq("id", id); if (error) throw error; }
export async function uploadImage(file: File) {
  const path = `${crypto.randomUUID()}.${file.name.split(".").pop() || "jpg"}`;
  const { error } = await supabase.storage.from("product-images").upload(path, file, { contentType: file.type });
  if (error) throw error;
  return supabase.storage.from("product-images").getPublicUrl(path).data.publicUrl;
}

export type Prefs = { orders: boolean; stock: boolean; reports: boolean };
export async function getProfile() {
  const { data, error } = await supabase.from("profiles").select("*").maybeSingle();
  if (error || !data) return null;
  return { role: data.role as string, name: data.full_name as string, email: (data.email ?? "") as string, phone: (data.phone ?? "") as string, prefs: data.prefs as Prefs };
}
async function uid() { return (await supabase.auth.getUser()).data.user!.id; }
export async function saveProfile(p: { name: string; email: string; phone: string }) {
  const { error } = await supabase.from("profiles").update({ full_name: p.name, email: p.email, phone: p.phone }).eq("id", await uid());
  if (error) throw error;
}
export async function savePrefs(prefs: Prefs) { const { error } = await supabase.from("profiles").update({ prefs }).eq("id", await uid()); if (error) throw error; }
export async function changePassword(current: string, next: string) {
  const email = (await supabase.auth.getUser()).data.user?.email ?? "";
  const check = await supabase.auth.signInWithPassword({ email, password: current });
  if (check.error) throw new Error("Current password is incorrect.");
  const { error } = await supabase.auth.updateUser({ password: next });
  if (error) throw error;
}

export const inPeriod = (o: Order, f: string) => { if (f === "All Dates" || f === "All time") return true; if (f === "Today" || f === "Yesterday") return matchDay(o.date, f); return new Date(o.ts).getTime() > Date.now() - (f === "Last 30 days" ? 30 : 365) * DAY; };
const pct = (a: number, b: number) => (b ? `${a >= b ? "+" : "-"}${Math.abs(((a - b) / b) * 100).toFixed(1)}%` : undefined);
export function analytics(orders: Order[]) {
  const ok = orders.filter(o => o.status !== "Cancelled");
  const sum = (l: Order[]) => l.reduce((s, o) => s + total(o), 0);
  const t = ok.filter(o => matchDay(o.date, "Today")), y = ok.filter(o => matchDay(o.date, "Yesterday"));
  const now = new Date();
  const monthly = Array.from({ length: 12 }, (_, k) => { const m = new Date(now.getFullYear(), now.getMonth() - (11 - k), 1); return { label: m.toLocaleString("en-US", { month: "short" }), value: sum(ok.filter(o => { const d = new Date(o.ts); return d.getFullYear() === m.getFullYear() && d.getMonth() === m.getMonth(); })) }; });
  const weekly = Array.from({ length: 12 }, (_, k) => { const end = now.getTime() - (11 - k) * 7 * DAY, start = end - 7 * DAY; return { label: new Date(end).toLocaleDateString("en-US", { month: "numeric", day: "numeric" }), value: sum(ok.filter(o => { const d = new Date(o.ts).getTime(); return d > start && d <= end; })) }; });
  const cat: Record<string, number> = { Tops: 0, Bottoms: 0, Outerwear: 0 };
  ok.forEach(o => o.items.forEach(i => { if (i.category) cat[i.category] += i.price * i.quantity; }));
  const catTotal = Object.values(cat).reduce((a, b) => a + b, 0);
  return { todayOrders: t.length, todaySales: Math.round(sum(t)), ordersChange: pct(t.length, y.length), salesChange: pct(sum(t), sum(y)), monthly, weekly, cat, catTotal };
}

export function periodStats(orders: Order[], period: string) {
  const ok = orders.filter(o => o.status !== "Cancelled");
  const sum = (l: Order[]) => l.reduce((s, o) => s + total(o), 0);
  const now = Date.now();
  const span = period === "Last 30 days" ? 30 * DAY : 365 * DAY;
  const within = (from: number, to: number) => ok.filter(o => { const t = new Date(o.ts).getTime(); return t > from && t <= to; });
  let cur = ok, prev: Order[] | null = null;
  if (period === "Today") { cur = ok.filter(o => matchDay(o.date, "Today")); prev = ok.filter(o => matchDay(o.date, "Yesterday")); }
  else if (period !== "All time") { cur = within(now - span, now); prev = within(now - 2 * span, now - span); }
  const cat: Record<string, number> = { Tops: 0, Bottoms: 0, Outerwear: 0 };
  cur.forEach(o => o.items.forEach(i => { if (i.category) cat[i.category] += i.price * i.quantity; }));
  const soldBy: Record<string, number> = {};
  cur.forEach(o => o.items.forEach(i => { soldBy[i.product] = (soldBy[i.product] || 0) + i.quantity; }));
  return { soldBy, orders: cur.length, sales: Math.round(sum(cur)), ordersChange: prev ? pct(cur.length, prev.length) : undefined, salesChange: prev ? pct(sum(cur), sum(prev)) : undefined, vs: period === "Today" ? "vs. yesterday" : period === "All time" ? "Since your first order" : "vs. previous period", cat, catTotal: Object.values(cat).reduce((x, y) => x + y, 0) };
}
export function allTime(orders: Order[]) {
  const ok = orders.filter(o => o.status !== "Cancelled");
  if (!ok.length) return [];
  const f = new Date(Math.min(...ok.map(o => new Date(o.ts).getTime()))), now = new Date();
  const n = (now.getFullYear() - f.getFullYear()) * 12 + now.getMonth() - f.getMonth() + 1;
  return Array.from({ length: n }, (_, k) => { const m = new Date(f.getFullYear(), f.getMonth() + k, 1); return { label: m.toLocaleString("en-US", { month: "short", year: n > 12 ? "2-digit" : undefined }), value: ok.filter(o => { const d = new Date(o.ts); return d.getFullYear() === m.getFullYear() && d.getMonth() === m.getMonth(); }).reduce((s, o) => s + total(o), 0) }; });
}
