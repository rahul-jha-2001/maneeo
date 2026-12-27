import type { components } from "@shared/api";

type S = components["schemas"];

export type Me = S["Me"];
export type MeSociety = S["MeSociety"];
export type MeFlat = S["MeFlat"];

export type GateData = S["GateData"];
export type GateFlat = S["GateFlat"];
export type GateGuard = S["GateGuard"];
export type GatePass = S["GatePass"];
export type GateHelp = S["GateHelp"];
export type EnrolOut = S["EnrolOut"];
export type ShiftIn = S["ShiftIn"];
export type ShiftOut = S["ShiftOut"];
export type GateEventIn = S["GateEventIn"];
export type NewVisit = S["NewVisit"];
export type SyncOut = S["SyncOut"];
export type CallNumber = S["CallNumber"];
export type VisitOut = S["VisitOut"];
export type VisitKind = VisitOut["kind"];
export type Decision = S["VisitFlat"]["decision"];

export type PassOut = S["PassOut"];
export type DailyHelpOut = S["DailyHelpOut"];
export type RequestSummary = S["RequestSummary"];
export type RequestDetail = S["RequestDetail"];
export type RequestStatus = RequestSummary["status"];
export type CategoryOut = S["CategoryOut"];
export type WorkerOut = S["WorkerOut"];
export type FlatDetail = S["FlatDetail"];
export type PersonOut = S["PersonOut"];
export type NotificationOut = S["NotificationOut"];
export type NoticeOut = S["NoticeOut"];
export type BlockOut = S["BlockOut"];
export type ChannelOut = S["ChannelOut"];
export type MessageOut = S["MessageOut"];
export type MessagePage = S["MessagePage"];
export type BlockedUser = S["BlockedUser"];
export type PhotoLink = S["PhotoLink"];
export type RegisterRow = S["RegisterRow"];
export type RegisterDetail = S["RegisterDetail"];
export type GateToday = S["GateToday"];
export type RequestCounts = S["RequestCounts"];
export type FlatDues = S["FlatDues"];
export type BillOut = S["BillOut"];
export type PaymentOut = S["PaymentOut"];
export type DuesList = S["DuesList"];
