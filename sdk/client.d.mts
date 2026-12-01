export type Format='CDF-1'|'CDF-2'|'CDF-5';
export type DataType='i1'|'char'|'i2'|'i4'|'f4'|'f8'|'u1'|'u2'|'u4'|'i8'|'u8';
export type Integer=number|string|bigint;
export type RawValue=number|string|bigint;
export type Attribute={name:string;text:string}|{name:string;dtype:DataType;values:RawValue[]};
export interface Document {
  format:Format;
  dimensions:{name:string;length:Integer;unlimited?:boolean}[];
  attributes?:Attribute[];
  variables:{name:string;dtype:DataType;dimensions:string[];attributes?:Attribute[];values?:RawValue[]}[];
}
export interface Section { start?:Integer[];count?:Integer[];stride?:Integer[]; }
export interface ReadOptions extends Section {physical?:boolean;axes?:number[];}
export interface ReadResult {shape:string[];dtype?:DataType;values:(number|string|null)[];summary?:Summary;}
export interface Summary {count:number;missing:number;minimum:number|null;maximum:number|null;mean:number|null;population_stddev:number|null;}
export interface VariableInfo {name:string;dtype:DataType;dimensions:string[];shape:string[];offset:string;record:boolean;attributes:Attribute[];}
export interface Metadata {format:Format;records:string;streaming:boolean;header_bytes:number;record_bytes:string;dimensions:{name:string;length:string;unlimited:boolean}[];variables:VariableInfo[];attributes:Attribute[];}
export interface Selection {dimension:string;start:Integer;count:Integer;stride?:Integer;}
export interface Batch {variable:string;values:RawValue[];}
export class MoonCDFError extends Error {code:string;constructor(code:string,message:string,options?:ErrorOptions);}
export interface MoonCDF {
  readonly backend:'js'|'wasm-gc';
  request(payload:unknown):unknown;
  inspect(file:Uint8Array):Metadata;
  read(file:Uint8Array,variable:string,options?:ReadOptions):ReadResult;
  stats(file:Uint8Array,variable:string,options?:Section):{summary:Summary;outside_valid_range:number;nonfinite:number};
  times(file:Uint8Array,variable:string):(string|null)[];
  reduce(file:Uint8Array,variable:string,axes:number[],reduction?:'mean'|'min'|'max'|'sum'|'count'|'stddev',options?:Section & {keep_dimensions?:boolean}):{shape:string[];values:(number|null)[];counts:number[]};
  coordinateWindow(file:Uint8Array,dimension:string,lower:number,upper:number,stride?:Integer):Selection;
  encode(document:Document):Uint8Array;
  subset(file:Uint8Array,selections:Selection[]):Uint8Array;
  append(file:Uint8Array,records:Integer,batches:Batch[]):Uint8Array;
  replace(file:Uint8Array,variable:string,values:(RawValue|null)[],options?:Section & {physical?:boolean}):Uint8Array;
  concatenate(files:Uint8Array[]):Uint8Array;
  convert(file:Uint8Array,format:Format):Uint8Array;
  attributes(file:Uint8Array,attributes:Attribute[]):Uint8Array;
  decodeTimes(values:number[],units:string,calendar?:string):string[];
}
export function createMoonCDF(options?:{backend?:'js'|'wasm-gc';jsModuleURL?:URL|string;wasmURL?:URL|string;wasmBytes?:Uint8Array}):Promise<MoonCDF>;
