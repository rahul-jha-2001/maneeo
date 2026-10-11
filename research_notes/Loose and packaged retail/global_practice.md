# Loose and Packaged Retail: Global Practice and the Indian Context

## How widespread is loose-versus-packaged selling globally?

### Takeaway
Selling one commodity in both bulk/variable quantities and fixed packs is a global retail pattern, not an India-only phenomenon. It appears in two different retail worlds: traditional and informal micro-retail, where affordability and local buying habits drive small-quantity sales, and formal bulk/refill retail, where food-safety, labelling, calibrated measurement, and reusable-container rules structure the same underlying workflow.

### Cited Findings
- The World Bank describes neighbourhood micro-retail shops across emerging markets using regional names such as *duka*, *kirana*, *warung*, and *sari-sari*, calling them central to the economic fabric of emerging and developing economies. This directly establishes that the retail format is not unique to India. — [World Bank, *Empowering Small Giants: Inclusive Embedded Finance for Micro-retailers*](https://documents1.worldbank.org/curated/en/099033125085035494/pdf/P181362-15a3703b-4670-4618-b775-99f0123b65ac.pdf)
- FAO describes informal retail and street sales as important, convenient sources of inexpensive food in low-income districts of Latin American cities, and notes that many small family-run food shops compete in those markets. — [FAO, *Major Food Supply and Distribution Problems*](https://www.fao.org/4/x6971e/x6971e04.htm)
- An FAO study of Ouagadougou documents cereals sold at multiple levels: sacks for semi-wholesale purchases, traditional measures for retail purchases, and rice by kilogram. It explicitly links micro-retail, retail, and semi-wholesale purchase units to household finances, storage capacity, purchase frequency, and rationing. — [FAO, consumer cereal-purchasing practices in Ouagadougou](https://www.fao.org/4/x6999f/x6999f08.htm)
- The same FAO material records maize sold in 100 kg sacks, 16.5 kg local measures, and 2.5 kg local measures, demonstrating a single commodity traded through several quantity presentations. — [FAO, cereal-product characteristics in Ouagadougou](https://www.fao.org/4/x6999f/x6999f07.htm)
- FAO documentation of African market information systems notes that grains such as maize, sorghum, cowpea, and rice are commonly sold in local containers whose equivalents are periodically calibrated against kilograms or litres. — [FAO, *First International Workshop on Farm Radio Broadcasting*](https://www.fao.org/4/x6721e/x6721e11.htm)
- In Europe, loose food is a recognized formal retail category. UK government guidance lists deli meat or cheese, unpackaged bread, market vegetables, and pick-and-mix sweets as examples and requires specified consumer information for loose foods. — [UK Government, *Food labelling: loose foods*](https://www.gov.uk/guidance/food-labelling-loose-foods)
- The EU Packaging and Packaging Waste Regulation defines requirements for refill stations, including measurement mechanisms, customer-visible hygiene and container rules, and an expectation that large retailers endeavour to allocate 10% of sales area to refill from 2030. — [Regulation (EU) 2025/40, Articles 28 and 51 and Annex VI](https://eur-lex.europa.eu/eli/reg/2025/40/oj?locale=en)
- The US FDA Food Code is a model for retail and food-service regulation. It permits consumer self-service operations under food-protection requirements and requires unpackaged displayed food to be protected against contamination, illustrating that bulk sale exists within a regulated formal-retail framework. — [FDA Food Code](https://www.fda.gov/food/fda-food-code); [FDA Food Code provisions on food display and self-service](https://www.fda.gov/downloads/food/guidanceregulation/retailfoodprotection/foodcode/ucm374510.pdf)
- GS1's global standards separately model fixed pack hierarchies and variable-measure products. A trade-item hierarchy can link an “each,” inner pack, case, and pallet, while variable-measure retail items can carry an actual weight, item count, and price at point of sale. — [GS1 Global Data Model trade-item hierarchy](https://www.gs1.org/standards/gs1-global-data-model-attribute-implementation-guide/16); [GS1 General Specifications, variable-measure retail items](https://ref.gs1.org/standards/genspecs/); [GS1 2D barcodes at retail POS](https://ref.gs1.org/guidelines/2d-in-retail/)

### Inferences
- “One underlying stock pool, multiple ways to sell it” is a general commerce problem. The software should therefore use universal concepts—stock unit, sale presentation, conversion quantity, and variable-measure sale—rather than an India-specific field such as `is_loose_product`.
- Traditional micro-retail and modern refill retail differ mainly in controls, not in inventory mathematics. Both require a normalized quantity, a measured or fixed sale quantity, a price basis, and a reliable conversion between them.
- Pack hierarchy and variable measure are related but distinct. A 12-cigarette pack is a fixed composition; 327 g of rice is a variable-measure sale. The product model should support both without forcing either into the other.

### Gaps
- No single authoritative global source quantifies the worldwide share of goods sold loose versus packaged across all product categories. The evidence is categorical and regional rather than one comparable global statistic.
- Country and local rules vary substantially; the cited US FDA Food Code is a model code adopted and modified by jurisdictions, not itself a complete statement of every US state's law.

## What is distinctive about India, and what is universal?

### Takeaway
India did not invent loose or break-pack retail. What is distinctive is the enormous scale and persistence of small, owner-managed kiranas, their proximity and relationship-based services, and the coexistence of formal packaged FMCG supply with informal subdivision and variable-quantity selling at the neighbourhood counter.

### Cited Findings
- A World Bank report describes India's food and grocery retail sector as dominated by small independent kirana stores and cites an estimate of more than 12 million such stores. — [World Bank, India enterprise report, Table 8](https://documents1.worldbank.org/curated/en/099940306292229445/pdf/IDU0e3fbb6ee04c8e0494c0a8240b47374fffa19.pdf)
- The World Bank's India Informal Sector Enterprise Survey includes grocery resale, fruit and vegetable sale, prepared-food sale, agricultural-product sale, and tobacco/pan retail as substantial observed business categories, although the portal warns that raw case counts are not population estimates. — [World Bank, India Informal Sector Enterprise Survey 2022](https://microdata.worldbank.org/catalog/6488/variable/V18)
- Research on Indian retail characterizes kiranas as small, family-owned, informally organized retailers that have remained important despite competition from formal organized retailers; home delivery is documented as a strategic practice. — [RePEc record for Chattopadhyay et al., *Strategizing in small informal retailers in India*](https://ideas.repec.org/a/kap/asiapa/v37y2020i3d10.1007_s10490-019-09662-4.html)
- An Indian retail policy analysis describes kiranas as small neighbourhood stores that are often cash-based and highlights proximity, credit, home delivery, and personalized service as reasons for their continued popularity. — [Observer Research Foundation, *Digitising Indian Retail*](https://www.orfonline.org/research/digitising-indian-retail-analysing-challenges-and-exploring-growth-models)
- The same economic logic appears elsewhere: FAO found that household financial capacity, ability to store food, frequency of use, and desire to ration consumption influence whether consumers buy cereals by sack, kilogram, or local retail measure in Burkina Faso. — [FAO, Ouagadougou consumer-purchasing study](https://www.fao.org/4/x6999f/x6999f08.htm)
- A World Bank supply-chain study in Lesotho records grocery stores serving both wholesale and retail customers, supplying informal street traders and restaurants, and buying or selling unpackaged produce in nonstandard units. — [World Bank, *Linking Smallholders to Markets*](https://documents.worldbank.org/curated/en/515391560754757314/pdf/Linking-Smallholders-to-Markets-A-Supplier-Development-Program-for-Vegetable-Farmers-in-Lesotho.pdf)

### Inferences
- Universal drivers are affordability, irregular cash flow, proximity, low household storage, freshness, convenience, and the ability to buy only the amount needed now.
- India-specific product design should focus less on inventing a unique inventory model and more on optimizing the workflow for very small shops: fast counter entry, familiar unit labels, mixed cash/UPI/credit transactions, customer relationships, and minimal setup burden.
- Because shopkeepers may purchase wholesale, receive cases or sacks, and sell both whole and broken quantities, purchasing units, stock units, and selling units should be separate concepts. For example: receive `1 sack = 25 kg`, hold `25,000 g`, and sell either `1 sack` or a measured weight.
- Traditional terms and local measures may be useful display aliases, but the legally and computationally authoritative quantity should remain a standard metric unit or count.

### Gaps
- The sources establish kirana scale and service characteristics but do not provide a nationally representative statistic for how many kiranas break rice, oil, cigarettes, or other products into loose units.
- The operational practice varies by state, city, product category, and enforcement environment. Product interviews and field observation are still needed before choosing defaults or terminology.

## What regulatory and health constraints matter in India?

### Takeaway
The software cannot assume that every packaged product may lawfully be opened and sold loose. Rice and many dry staples can be supported as measured retail goods subject to food-safety and legal-metrology controls; edible oil is specifically restricted to packed, marked, and labelled containers unless a state exemption applies; cigarette singles remain common but are a serious public-health issue and are restricted in some states even though India had no nationwide single-stick ban in the WHO's 2025 country profile.

### Cited Findings

#### Weights, measures, and packaged commodities

- India's Legal Metrology Act requires units to follow the metric system and prohibits quoting prices, invoices, quantities, or transaction measurements outside standard units. — [India Code, Legal Metrology Act 2009, sections 4–11](https://www.indiacode.nic.in/bitstream/123456789/19938/1/legalmetrologyactocr.pdf)
- Section 24 requires a weight or measure intended for transactions to be verified before use. The Government Services Portal describes this verification requirement directly. — [National Government Services Portal, verification and reverification of weights and measures](https://services.india.gov.in/service/detail/verification-and-reverification-of-weights-and-measures)
- The Department of Consumer Affairs states that loose commodities are not covered by the Legal Metrology (Packaged Commodities) Rules; those rules cover pre-packaged commodities. This does not exempt the weighing transaction itself from the Legal Metrology Act. — [Department of Consumer Affairs, Packaged Commodities FAQ, question 22](https://consumeraffairs.nic.in/sites/default/files/file-uploads/latestnews/LM_FAQs.pdf); [Department of Consumer Affairs, Legal Metrology overview](https://consumeraffairs.gov.in/pages/weight-and-measures)
- The Packaged Commodities Rules require declarations such as manufacturer or packer details, generic name, net quantity, MRP, unit sale price, consumer-care details, and relevant date information for commodities that are pre-packed for retail sale. — [Press Information Bureau / Department of Consumer Affairs summary of the Rules](https://consumeraffairs.nic.in/sites/default/files/14-July-2024.pdf)

#### Food safety and loose staples

- FSSAI requires food businesses to follow food-safety management and hygienic-practice requirements under Schedule 4; the official page explicitly includes requirements for petty food operators and street-food vendors as well as manufacturing, processing, packaging, storage, and distribution. — [FSSAI, Hygiene Requirements](https://fssai.gov.in/inspection/hygiene-requirements)
- FSSAI publishes inspection checklists based on Schedule 4 for business activities including retail, indicating that loose-food workflows must still be designed around handling and hygiene controls. — [FSSAI, Food Safety Inspection Checklists](https://fssai.gov.in/inspection/inspection-matrices)
- UK and EU rules are not applicable law in India, but they demonstrate the types of consumer information and hygiene controls formal systems commonly attach to loose and refill sales: allergens for loose food, suitable food-contact packaging, acceptable customer containers, and visible refill hygiene instructions. — [UK food labelling and packaging overview](https://www.gov.uk/food-labelling-and-packaging/overview); [EU Regulation 2025/40](https://eur-lex.europa.eu/eli/reg/2025/40/oj?locale=en)

#### Edible oil

- FSSAI's current consolidated Prohibition and Restriction of Sales regulations state that edible oil may not be sold unless it conforms to quality standards and is packed in a container, marked, and labelled as specified. The regulation permits a state government to grant a public-interest exemption for specific circumstances and a specific period through an Official Gazette notification. — [FSSAI, consolidated Prohibition and Restriction of Sales regulations, Version XI, 2 April 2025](https://fssai.gov.in/upload/uploadfiles/files/Comp_Prohibition%20and%20Restrcition%20of%20sales%20XI_01042025.pdf)
- FSSAI licensing material likewise states that a food business operator must not sell edible oil that is not packed, marked, and labelled unless the Food Safety Commissioner has issued a specific public-interest exemption. — [FSSAI, consolidated Licensing Regulations](https://www.fssai.gov.in/upload/uploadfiles/files/Compendium_Licensing_Regulations_04_08_2021.pdf)

#### Cigarettes and single-stick sales

- India's COTPA prohibits tobacco sales to people under 18 and within 100 yards of educational institutions, and requires specified warnings on tobacco packages. — [Ministry of Health and Family Welfare, COTPA 2003](https://ntcp.mohfw.gov.in/assets/document/Acts-Rules-Regulations/COTPA-2003-English-Version.pdf)
- WHO's *Report on the Global Tobacco Epidemic 2025* country profile for India reports “No” for a national law banning the sale of single sticks. — [WHO, India MPOWER 2025 country profile](https://cdn.who.int/media/docs/default-source/country-profiles/tobacco/gtrc-2025/tobacco-2025-ind.pdf?download=true)
- A global tobacco-law database explains the nuance: Indian national law does not specifically prohibit single sticks, but several state governments have treated loose sales as violations of pack-warning rules. — [Tobacco Control Laws, India sales restrictions](https://www.tobaccocontrollaws.org/legislation/india/sales-restrictions/sales-restrictions)
- The WHO Framework Convention on Tobacco Control's Article 16 implementation framework tracks whether parties prohibit cigarettes sold individually or in small packets because such sales increase affordability to minors. — [WHO FCTC, Article 16](https://extranet.who.int/fctcapps/fctcapps/fctc/implementation-database/treaty_provisions/article-16)
- A 2015 multi-jurisdiction survey estimated that nearly 75% of cigarettes sold annually in India were sold as single sticks; the authors linked singles to affordability, youth access, weakened pack warnings, and reduced tax effectiveness. This is an estimate from a study, not an official current market statistic. — [PubMed, Lal et al., *The Single Cigarette Economy in India*](https://pubmed.ncbi.nlm.nih.gov/26225713/)
- Single-stick retail is also documented outside India. An analysis covering smokers in African and South Asian countries reports that more than two-thirds of respondents who smoked in India, Kenya, and Zambia bought their last cigarette as a single stick. — [BMJ/PMC, *An overlooked market: loose cigarettes, informal vendors and their implications for tobacco taxation*](https://pmc.ncbi.nlm.nih.gov/articles/PMC11503073/)
- Mexico has prohibited single cigarettes for years, yet WHO's 2023 GATS fact sheet reports that 47.7% of surveyed adult smokers last purchased cigarettes as single sticks. — [WHO, Mexico GATS 2023 fact sheet](https://cdn.who.int/media/docs/default-source/ncds/ncd-surveillance/data-reporting/mexico/mex_gats2023-factsheet.pdf?download=true); [peer-reviewed Mexico trend study](https://pmc.ncbi.nlm.nih.gov/articles/PMC4465400/)
- WHO reported that Indonesia's 2024 tobacco reforms included a ban on single-stick cigarette sales, showing that the practice and policy concern also occur in Southeast Asia. — [WHO Indonesia, 30 May 2025](https://www.who.int/indonesia/news-room/item/30-05-2025-world-no-tobacco-day-2025--who-hails-indonesia-s-bold-reforms--calls-for-decisive-action-on-standardized-packaging)

### Inferences
- The inventory engine should be neutral and general, but sale eligibility should be category- and jurisdiction-aware. A conversion definition such as `1 pack = 12 each` does not itself mean the app should enable `sell 1 each` for every regulated product.
- For an India-first MVP, edible oil sold loose should be disabled by default or clearly marked unsupported unless the operator can establish that a valid local exemption applies. This is a product-risk recommendation derived from the cited FSSAI rule, not a legal opinion.
- Tobacco should not be used as the friendly onboarding example. If tobacco inventory is supported, the app needs age/restricted-sale warnings, state-configurable rules, and no UX that encourages single-stick sales. Whether to permit a particular store's transaction requires current state-specific legal review.
- The billing record for measured goods should retain the actual measured quantity, the standard unit, the unit price, the total, and the selling-option conversion used. This supports customer clarity, stock reconciliation, and possible legal-metrology inspection.
- A verified weighing scale is an external compliance object. The MVP need not integrate electronically with it, but the product should avoid implying that a phone-estimated quantity is a legally valid trade measurement.
- Repacking goods in advance is different from weighing a loose quantity in the customer's presence. The former may become a pre-packaged commodity with declaration obligations; the UX should distinguish `weigh now` from `prepacked by store` rather than treating them as identical.

### Gaps
- India has state-level enforcement and exemption variation. No reliable single source found in this research enumerates every current state restriction on loose cigarettes or every state exemption for unpackaged edible oil as of October 2026.
- This research does not constitute legal advice. Before launch, counsel or a qualified compliance specialist should validate tobacco, food, packaging, and legal-metrology behavior for each operating state.
- The precise labelling duties when a shopkeeper repacks rice or another staple in advance depend on facts such as who packs it, when, how it is offered, and the package type; those scenarios require a dedicated India compliance review.
